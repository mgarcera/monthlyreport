#!/usr/bin/env Rscript

# Render the all-data bookdown report (no period filter).
# Run build_data.R first if the source CSV has changed.

library(here)
source(here("R", "config.R"))

bookdown::render_book(
  here("index.Rmd"),
  output_format = "bookdown::gitbook",
  output_dir    = here("outputs", "all"),
  params        = list(
    report_type   = "all",
    report_period = NULL,
    report_year   = REPORT_YEAR
  )
)
