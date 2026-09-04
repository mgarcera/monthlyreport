# =============================================================================
# SR Flex Question (FQ) Data Reshaping Pipeline
# =============================================================================
#
# PURPOSE:
#   Takes raw service request (SR) flex question data — where each row is a
#   single question/answer pair — and reshapes it into a wide format where
#   each question becomes its own column.
#
# COLUMN CONTRACT:
#   Columns are located by *header name*, not position. CANONICAL_COLUMNS below
#   lists the accepted aliases for each internal name; anything else in the
#   export is ignored. A missing column stops the build with a message naming
#   the file and the aliases that were tried.
#
#   This replaced a positional select(1:11) on Sep 4 2026. The positional read
#   survived the July 2026 export change only by luck — the contents of columns
#   3, 8 and 9 changed while their positions held, and the failure surfaced as
#   100% NA compliance at render time rather than as an error. Name-based
#   lookup fails loudly instead.
#
# EXPORT VARIANTS SEEN SO FAR:
#   - through Jun 2026: "Work Order: Type Short Code", "Created Date",
#     "XCoord" / "YCoord" (State Plane, EPSG:3435)
#   - Jul 2026 onward:  "Type Code Name" (full type names), "Start Date",
#     "Latitude" / "Longitude" (WGS84 — note the axis order flips, the column
#     that held easting now holds latitude)
#
#   normalize_export_schema() converts both variants back to the canonical
#   internal contract — short codes in wo_tc, EPSG:3435 easting / northing in
#   xcoord / ycoord — so downstream chapters need no changes.
#
# MULTIPLE EXPORTS:
#   reshape_flex_data() accepts a vector of paths (one per quarter, say) and
#   row-binds them. Where a work order appears in more than one file, only the
#   rows from the file listed last survive, so overlapping exports cannot
#   double-count. Repeat answers *within* one file are left alone — those are
#   legitimate multi-answer questions, and the pivot collapses them with " | ".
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
# COLUMN CONTRACT + PER-FILE READER
# =============================================================================

# Internal name -> header names accepted for it, in preference order.
CANONICAL_COLUMNS <- list(
  status       = c("Status"),
  wo_number    = c("Work Order Number"),
  wo_tc        = c("Work Order: Type Short Code", "Type Code Name"),
  created_date = c("Created Date", "Start Date"),
  end_date     = c("End Date"),
  age          = c("Age"),
  xcoord       = c("XCoord", "Latitude"),
  ycoord       = c("YCoord", "Longitude"),
  fq           = c("Question"),
  fa           = c("Answer")
)

select_canonical_columns <- function(df, source_label) {

  have <- tolower(trimws(names(df)))

  idx <- vapply(CANONICAL_COLUMNS, function(aliases) {
    hit <- match(tolower(aliases), have)
    hit <- hit[!is.na(hit)]
    if (length(hit)) hit[1L] else NA_integer_
  }, integer(1))

  missing <- names(idx)[is.na(idx)]
  if (length(missing)) {
    detail <- vapply(missing, function(nm) {
      sprintf("%s (looked for: %s)", nm, paste(CANONICAL_COLUMNS[[nm]], collapse = " / "))
    }, character(1))
    stop("Export '", source_label, "' is missing required column(s): ",
         paste(detail, collapse = "; "),
         ". Add the new header name to CANONICAL_COLUMNS in SR_FQ_Reshape.R.")
  }

  out <- df[, idx, with = FALSE]
  setnames(out, names(CANONICAL_COLUMNS))
  out
}

# Read one export and report what it contained, so a short or mislabeled file
# is visible in the build log rather than discovered in the rendered book.
read_flex_export <- function(report_path) {

  if (!file.exists(report_path)) stop("Report not found: ", report_path)

  label <- basename(report_path)
  df <- select_canonical_columns(fread(report_path), label)

  spans <- suppressWarnings(as.Date(sub(",.*$", "", df$created_date), format = "%m/%d/%Y"))
  message(sprintf(
    "  %-28s %10s rows  %7s work orders  %s .. %s",
    label,
    format(nrow(df), big.mark = ","),
    format(uniqueN(df$wo_number), big.mark = ","),
    if (all(is.na(spans))) "?" else format(min(spans, na.rm = TRUE)),
    if (all(is.na(spans))) "?" else format(max(spans, na.rm = TRUE))
  ))

  df[, source_file := label]
  df
}


# =============================================================================
# FUNCTION: reshape_flex_data
# =============================================================================
# report_paths may be a single path or a vector of them (see MULTIPLE EXPORTS
# in the header block).

reshape_flex_data <- function(report_paths, col_map_path) {

  if (!file.exists(col_map_path)) stop("Col map not found: ", col_map_path)

  message("  Reading ", length(report_paths), " Salesforce export(s):")
  parts <- lapply(report_paths, read_flex_export)
  df <- rbindlist(parts, use.names = TRUE)

  # Where a work order appears in more than one export, keep only the rows from
  # the file listed last. Repeat answers inside a single file are untouched.
  if (length(report_paths) > 1) {
    df[, source_rank := match(source_file, basename(report_paths))]
    df[, keep_rank := max(source_rank), by = wo_number]
    dropped <- df[source_rank != keep_rank, .N]
    if (dropped > 0) {
      overlapped <- df[source_rank != keep_rank, uniqueN(wo_number)]
      message(sprintf(
        "  Dropped %s duplicate row(s) for %s work order(s) present in more than one export.",
        format(dropped, big.mark = ","), format(overlapped, big.mark = ",")
      ))
      df <- df[source_rank == keep_rank]
    }
    df[, c("source_rank", "keep_rank") := NULL]
  }
  df[, source_file := NULL]

  message(sprintf("  Combined: %s rows, %s work orders.",
                  format(nrow(df), big.mark = ","),
                  format(uniqueN(df$wo_number), big.mark = ",")))

  col_map <- fread(col_map_path)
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
