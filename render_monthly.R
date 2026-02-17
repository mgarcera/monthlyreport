# Render the monthly bookdown report.
# Run build_data.R first if the source CSV has changed.

bookdown::render_book(
  "index.Rmd",
  output_format = "bookdown::gitbook",
  output_dir    = "outputs/monthly",
  params        = list(
    report_type  = "monthly",
    period_value = "2026-01"   # update each cycle: YYYY-MM
  )
)
