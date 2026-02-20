# Render the monthly bookdown report.
# Run build_data.R first if the source CSV has changed.

library(here)
source(here("R", "config.R"))

bookdown::render_book(
  here("index.Rmd"),
  output_format = "bookdown::gitbook",
  output_dir    = here("outputs", "monthly"),
  params        = list(
    report_type   = "monthly",
    report_period = REPORT_PERIOD_MONTHLY,
    report_year   = REPORT_YEAR
  )
)
