#!/usr/bin/env Rscript

# Render the framework review HTML (all-data report).
# Run build_data.R first if the source CSV has changed.

rmarkdown::render(
  "report_framework_review.Rmd",
  output_format = "html_document"
)
