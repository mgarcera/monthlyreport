# Cadence-specific settings for the weekly report.
# Update these values when the weekly dataset or period changes.

library(here)

CADENCE_REPORT_TYPE   <- "weekly"
# Optional: set to a number to override the default period from R-scripts/utils/mainconfig.R.
REPORT_PERIOD_OVERRIDE <- NULL
CADENCE_REPORT_PERIOD <- if (!is.null(REPORT_PERIOD_OVERRIDE)) {
  REPORT_PERIOD_OVERRIDE
} else {
  REPORT_PERIOD_WEEKLY
}
CADENCE_REPORT_YEAR   <- REPORT_YEAR

# Single-file CSV path for this cadence.
CADENCE_DATA_CSV <- here("data", "weekly", "sr_weekly.csv")
