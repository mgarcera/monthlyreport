# Render the quarterly bookdown report.
# Run build_data.R first if the source CSV has changed.

library(here)
source(here("R-scripts", "utils", "mainconfig.R"))
source(here("cadence_reports", "quarterly", "quarterlyconfig.R"))

old_wd <- getwd()
setwd(here("cadence_reports", "quarterly"))
on.exit(setwd(old_wd), add = TRUE)

bookdown::render_book(
  "quarterly-index.Rmd",
  output_format = "bookdown::gitbook",
  output_dir    = "_book",
  params        = list(
    report_type   = CADENCE_REPORT_TYPE,
    report_period = CADENCE_REPORT_PERIOD,
    report_year   = CADENCE_REPORT_YEAR
  )
)

# Ensure index.html exists for hosting convenience.
index_target <- here("cadence_reports", "quarterly", "_book", "index.html")
main_html <- here("cadence_reports", "quarterly", "_book", "_main.html")
section_html <- here("cadence_reports", "quarterly", "_book", "section.html")
if (file.exists(main_html)) {
  file.copy(main_html, index_target, overwrite = TRUE)
} else if (file.exists(section_html)) {
  file.copy(section_html, index_target, overwrite = TRUE)
}
