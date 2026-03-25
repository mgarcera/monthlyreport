# Render the quarterly stakeholder bookdown report (single-page HTML).
# Run build_data.R first if the source CSV has changed.

library(here)
source(here("R-scripts", "utils", "mainconfig.R"))
source(here("cadence_reports", "quarterly", "quarterlyconfig.R"))

old_wd <- getwd()
setwd(here("cadence_reports", "quarterly"))
on.exit(setwd(old_wd), add = TRUE)

stakeholder_output_dir <- "_book_stakeholder"
report_params <- list(
  report_type   = CADENCE_REPORT_TYPE,
  report_period = CADENCE_REPORT_PERIOD,
  report_year   = CADENCE_REPORT_YEAR
)

bookdown::render_book(
  "quarterly-index.Rmd",
  output_format = "bookdown::gitbook",
  output_dir    = stakeholder_output_dir,
  output_options = list(
    split_by = "none",
    self_contained = TRUE,
    config = list(
      search = FALSE,
      download = NULL,
      sharing = list(all = FALSE),
      edit = NULL
    )
  ),
  params        = report_params
)

# Generate PDF for stakeholder open-in-new-tab button.
pdf_ok <- TRUE
tryCatch(
  {
    bookdown::render_book(
      "quarterly-index.Rmd",
      output_format = "bookdown::pdf_book",
      output_dir = stakeholder_output_dir,
      output_options = list(
        includes = list(
          in_header = here("assets-root", "preamble.pdf.tex")
        ),
        latex_engine = "xelatex",
        citation_package = "natbib",
        keep_tex = TRUE,
        classoption = "openany"
      ),
      params = report_params
    )
  },
  error = function(e) {
    pdf_ok <<- FALSE
    message("PDF render failed: ", conditionMessage(e))
  }
)

# Ensure index.html exists for stakeholder sharing.
out_dir <- here("cadence_reports", "quarterly", stakeholder_output_dir)
index_target <- file.path(out_dir, "index.html")
candidate_html <- list.files(out_dir, pattern = "\\.html$", full.names = TRUE)
candidate_html <- candidate_html[basename(candidate_html) != "index.html"]
report_html <- candidate_html[grepl("^star-.*\\.html$", basename(candidate_html))]
if (length(report_html) == 0) {
  report_html <- candidate_html
}
if (length(report_html) > 0) {
  file.copy(report_html[[1]], index_target, overwrite = TRUE)
}

if (!pdf_ok) {
  message("Quarterly stakeholder HTML generated, but PDF is unavailable.")
}
