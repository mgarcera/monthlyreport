#!/usr/bin/env Rscript

# Render the all-data bookdown report (no period filter).
# Run build_data.R first if the source CSV has changed.

bookdown::render_book(
  "index.Rmd",
  output_format = "bookdown::gitbook",
  output_dir    = "outputs/all",
  params        = list(
    report_type  = "all",
    period_value = "ALL"
  )
)
