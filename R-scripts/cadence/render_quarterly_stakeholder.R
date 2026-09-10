# Render the quarterly stakeholder bookdown report (single-page HTML).
# Run build_data.R first if the source CSV has changed.

library(here)
source(here("R-scripts", "utils", "mainconfig.R"))
source(here("cadence_reports", "quarterly", "quarterlyconfig.R"))

stakeholder_output_dir <- "_book_stakeholder"
input_file <- "quarterly-index.Rmd"
report_params <- list(
  report_type   = CADENCE_REPORT_TYPE,
  report_period = CADENCE_REPORT_PERIOD,
  report_year   = CADENCE_REPORT_YEAR
)
quarterly_dir <- here("cadence_reports", "quarterly")
book_filename <- yaml::read_yaml(file.path(quarterly_dir, "_bookdown.yml"))$book_filename

withr::with_dir(quarterly_dir, {
  bookdown::render_book(
    input_file,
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
        input_file,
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

  # Stamp PDF/TeX with the report period so downloads carry the right date.
  stamped <- sprintf("%s-%d-Q%d", book_filename, CADENCE_REPORT_YEAR, CADENCE_REPORT_PERIOD)
  for (ext in c(".pdf", ".tex")) {
    src <- file.path(out_dir, paste0(book_filename, ext))
    if (file.exists(src)) file.rename(src, file.path(out_dir, paste0(stamped, ext)))
  }
  index_target <- file.path(out_dir, "index.html")
  candidate_html <- list.files(out_dir, pattern = "\\.html$", full.names = TRUE)
  candidate_html <- candidate_html[basename(candidate_html) != "index.html"]
  report_html <- candidate_html[grepl("^star-.*\\.html$", basename(candidate_html))]
  expected_html <- file.path(out_dir, paste0(book_filename, ".html"))
  if (file.exists(expected_html)) {
    report_html <- expected_html
  } else if (length(report_html) == 0) {
    report_html <- candidate_html
  }
  if (length(report_html) > 0) {
    report_html_path <- if (length(report_html) == 1) report_html else report_html[[1]]
    file.copy(report_html_path, index_target, overwrite = TRUE)
  }

  if (!pdf_ok) {
    # A failed PDF used to leave the previous cycle's .pdf and .tex on disk under this cycle's
    # name and exit 0, which is how a stale PDF nearly shipped on Sep 10 2026. Fail loudly.
    stop("Quarterly stakeholder HTML generated, but the PDF failed to compile; the .pdf/.tex on disk are stale.")
  }
})
