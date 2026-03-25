# Render the monthly bookdown report as a SINGLE HTML file.
# All chapters are merged into one page with a sidebar TOC.
# Run build_data.R first if the source CSV has changed.

library(here)
source(here("R-scripts", "utils", "mainconfig.R"))
source(here("cadence_reports", "monthly", "monthlyconfig.R"))

old_wd <- getwd()
setwd(here("cadence_reports", "monthly"))
on.exit(setwd(old_wd), add = TRUE)

bookdown::render_book(
  "monthly-index.Rmd",
  output_format = bookdown::gitbook(
    css = c(
      "../../assets-root/style-root.css",
      "../../assets-root/style.stakeholder.shared.css"
    ),
    includes = rmarkdown::includes(
      after_body = "../../assets-root/stakeholder-nav.include.html"
    ),
    split_by = "none",
    config = list(
      toc = list(
        collapse = "subsection",
        before = '<li><a href="./">STAR Monthly Report</a></li>',
        after  = '<li><a href="https://github.com/rstudio/bookdown" target="blank">Published with bookdown</a></li>'
      ),
      fontsettings = list(theme = "white", family = "sans", size = 2),
      edit = NULL,
      sharing = list(facebook = FALSE, twitter = FALSE, all = FALSE)
    )
  ),
  output_dir = "_book_single",
  params = list(
    report_type   = CADENCE_REPORT_TYPE,
    report_period = CADENCE_REPORT_PERIOD,
    report_year   = CADENCE_REPORT_YEAR
  )
)

# Copy to index.html for convenience
single_html <- here("cadence_reports", "monthly", "_book_single", "_main.html")
index_html  <- here("cadence_reports", "monthly", "_book_single", "index.html")
if (file.exists(single_html)) {
  file.copy(single_html, index_html, overwrite = TRUE)
  message("Single-file report: ", index_html)
}
