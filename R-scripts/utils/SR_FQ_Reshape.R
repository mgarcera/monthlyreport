# =============================================================================
# SR Flex Question (FQ) Data Reshaping Pipeline
# =============================================================================
#
# PURPOSE:
#   Takes raw service request (SR) flex question data — where each row is a
#   single question/answer pair — and reshapes it into a wide format where
#   each question becomes its own column.
#
# MINIMAL EXPORT LAYOUT (11 columns):
#   1  Status                                    → status
#   2  Work Order Number                         → wo_number
#   3  Work Order: Type Short Code               → wo_tc
#   4  Service Request: Service Request Number   (dropped — not used by report)
#   5  Created Date                              → created_date
#   6  End Date                                  → end_date
#   7  Age                                       → age
#   8  XCoord                                    → xcoord
#   9  YCoord                                    → ycoord
#  10  Question                                  → fq
#  11  Answer                                    → fa
#
# EXPORT VARIANT (July 2026 onward):
#   Salesforce changed the export without changing column positions 1-11, so
#   the positional select below still lines up. Two column *contents* changed:
#     - col 3 is now "Type Code Name" (full names) instead of the short code
#     - cols 8/9 are now WGS84 Latitude/Longitude instead of State Plane
#       XCoord/YCoord — note the axis order also flips (col 8 was easting,
#       it is now latitude)
#   Columns 12-13 ("Service Request Origin", "Created By: Department") are new
#   and currently unused by the report.
#
#   normalize_export_schema() below converts both variants back to the
#   canonical internal contract — short codes in wo_tc, EPSG:3435 easting /
#   northing in xcoord / ycoord — so downstream chapters need no changes.
#
# =============================================================================

library(dplyr)
library(data.table)


# =============================================================================
# FUNCTION: normalize_export_schema
# =============================================================================
# Maps the July-2026 export variant back onto the canonical internal contract.
# Both mappings are verified against the Q2 2026 overlap between the old
# "q2 export.csv" and the new export: all five type counts match exactly
# (TBC 11,137 / TBH 949 / TBG 295 / TBA 21 / TBE 11).

TYPE_NAME_TO_CODE <- c(
  "Shelter Request"                 = "TBC",
  "Senior Well-Being Check Request" = "TBH",
  "Crisis Referral"                 = "TBG",
  "Fire Assistance"                 = "TBA",
  "Relocation Request"              = "TBE"
)

normalize_export_schema <- function(df) {

  # --- Type codes ------------------------------------------------------------
  # Leave rows that already carry a short code untouched, so older exports
  # keep working unchanged.
  needs_code <- df$wo_tc %in% names(TYPE_NAME_TO_CODE)
  if (any(needs_code)) {
    unmapped <- setdiff(
      unique(df$wo_tc[!needs_code & !is.na(df$wo_tc) & nzchar(df$wo_tc)]),
      TYPE_NAME_TO_CODE
    )
    if (length(unmapped)) {
      warning(
        "Unrecognized work order type(s) left as-is: ",
        paste(unmapped, collapse = ", "),
        ". Add them to TYPE_NAME_TO_CODE in SR_FQ_Reshape.R."
      )
    }
    df[needs_code, wo_tc := unname(TYPE_NAME_TO_CODE[wo_tc])]
    message("  Normalized ", format(sum(needs_code), big.mark = ","),
            " rows from type names to short codes.")
  }

  # --- Coordinates -----------------------------------------------------------
  # Detect WGS84 by magnitude: State Plane Illinois East values are ~1e6 feet,
  # so anything inside degree range is the new lat/long form. Col 8 is the
  # latitude in that variant, col 9 the longitude.
  x <- suppressWarnings(as.numeric(df$xcoord))
  y <- suppressWarnings(as.numeric(df$ycoord))
  usable <- !is.na(x) & !is.na(y) & (x != 0 | y != 0)

  if (any(usable) && all(abs(x[usable]) <= 90) && all(abs(y[usable]) <= 180)) {
    pts <- sf::st_as_sf(
      data.frame(lon = y[usable], lat = x[usable]),
      coords = c("lon", "lat"),
      crs = 4326
    )
    proj <- sf::st_coordinates(sf::st_transform(pts, 3435))

    df[, xcoord := NA_real_]
    df[, ycoord := NA_real_]
    df[usable, xcoord := proj[, "X"]]
    df[usable, ycoord := proj[, "Y"]]
    message("  Reprojected ", format(sum(usable), big.mark = ","),
            " coordinate pairs from WGS84 to EPSG:3435.")
  }

  df
}


# =============================================================================
# FUNCTION: reshape_flex_data
# =============================================================================

reshape_flex_data <- function(report_path, col_map_path) {

  if (!file.exists(report_path)) stop("Report not found: ", report_path)
  if (!file.exists(col_map_path)) stop("Col map not found: ", col_map_path)

  # Read raw data — select only the columns used by the report
  # Keep metadata for all work orders, even if they have no answered flex questions.
  df <- fread(report_path) %>%
    select(
      status       = 1,
      wo_number    = 2,
      wo_tc        = 3,
      created_date = 5,
      end_date     = 6,
      age          = 7,
      xcoord       = 8,
      ycoord       = 9,
      fq           = 10,
      fa           = 11
    )

  col_map <- fread(col_map_path)
  setnames(df, tolower(trimws(names(df))))
  setnames(col_map, tolower(trimws(names(col_map))))

  # Fold newer export variants onto the canonical schema before anything
  # downstream keys off wo_tc or the coordinate pair.
  df <- normalize_export_schema(df)

  # Extract metadata — one row per work order
  meta <- unique(df, by = "wo_number")[, .(
    wo_number, wo_tc, status,
    created_date, end_date, age,
    xcoord, ycoord
  )]

  # Only answered flex questions should become wide columns.
  df_answers <- df[fa != ""]

  setkey(col_map, wo_tc, fq)
  df_answers[col_map, fq_short := i.fq_short, on = .(wo_tc, fq)]
  df_answers[is.na(fq_short), fq_short := make.names(fq)]

  # Pivot to wide: one row per work order, one column per question
  df_wide <- suppressWarnings(
    dcast(df_answers, wo_number + wo_tc ~ fq_short,
          value.var = "fa",
          fun.aggregate = function(x) paste(x, collapse = " | "))
  )

  df_wide <- df_wide[meta, on = .(wo_number, wo_tc)]
  return(df_wide)
}
