#!/usr/bin/env Rscript

# Render the all-data bookdown report (no period filter).
# Run build_data.R first if the source CSV has changed.

library(here)
source(here("R-scripts", "utils", "mainconfig.R"))

bookdown::render_book(
  here("cadence_reports", "weekly", "weekly-index.Rmd"),
  output_format = "bookdown::gitbook",
  output_dir    = here("weekly", "_book_all"),
  params        = list(
    report_type   = "all",
    report_period = NULL,
    report_year   = REPORT_YEAR
  )
)
