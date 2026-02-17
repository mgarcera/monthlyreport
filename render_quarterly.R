# Render the quarterly bookdown report.
# Run build_data.R first if the source CSV has changed.

bookdown::render_book(
  "index.Rmd",
  output_format = "bookdown::gitbook",
  output_dir    = "outputs/quarterly",
  params        = list(
    report_type  = "quarterly",
    period_value = "2026-Q1"   # update each cycle: YYYY-Q#
  )
)
