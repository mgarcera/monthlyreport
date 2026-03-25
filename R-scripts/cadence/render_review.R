#!/usr/bin/env Rscript

# Render the framework review HTML (all-data report).
# Run build_data.R first if the source CSV has changed.

library(here)

rmarkdown::render(
  here("docs", "report_framework_review.Rmd"),
  output_format = "html_document"
)
