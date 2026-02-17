# Render the weekly bookdown report.
# Run build_data.R first if the source CSV has changed.

bookdown::render_book(
  "index.Rmd",
  output_format = "bookdown::gitbook",
  output_dir    = "outputs/weekly",
  params        = list(
    report_type  = "weekly",
    period_value = "2026-W04"   # update each cycle: YYYY-W##
  )
)
