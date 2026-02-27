# Render the weekly bookdown report.
# Run build_data.R first if the source CSV has changed.

library(here)
source(here("R", "config.R"))

book_dir <- here("R","reporting_scripts","rendering","Weekly_Report")

old <- getwd()
setwd(book_dir)
on.exit(setwd(old), add = TRUE)

bookdown::render_book(
  input = "index.Rmd",
  output_format = "bookdown::gitbook",
  output_dir    = here("outputs", "weekly"),
  params        = list(
    report_type   = "weekly",
    report_period = REPORT_PERIOD_WEEKLY,
    report_year   = REPORT_YEAR
  )
)
