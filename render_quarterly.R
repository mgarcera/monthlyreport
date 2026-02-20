# Render the quarterly bookdown report.
# Run build_data.R first if the source CSV has changed.

library(here)
source(here("R", "config.R"))

bookdown::render_book(
  here("index.Rmd"),
  output_format = "bookdown::gitbook",
  output_dir    = here("outputs", "quarterly"),
  params        = list(
    report_type   = "quarterly",
    report_period = REPORT_PERIOD_QUARTERLY,
    report_year   = REPORT_YEAR
  )
)
