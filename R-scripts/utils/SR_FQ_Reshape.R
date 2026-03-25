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
# =============================================================================

library(dplyr)
library(data.table)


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
