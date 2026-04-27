capsule <- function(text, html_class = "figure-title") {
  if (knitr::is_latex_output()) {
    return(knitr::asis_output(paste0("\\capsule{", text, "}")))
  }
  knitr::asis_output(paste0("<div class=\"", html_class, "\">", text, "</div>"))
}

spacer <- function(size = "lg") {
  size_map <- list(
    sm = list(latex = "0.6em", html = "12px"),
    md = list(latex = "1.2em", html = "18px"),
    lg = list(latex = "1.8em", html = "24px")
  )
  spec <- size_map[[size]]
  if (is.null(spec)) {
    spec <- size_map$md
  }

  if (knitr::is_latex_output()) {
    return(knitr::asis_output(paste0("\\vspace{", spec$latex, "}\n")))
  }
  knitr::asis_output(
    paste0(
      "<div class=\"report-spacer report-spacer--", size, "\" style=\"height:",
      spec$html,
      "\"></div>"
    )
  )
}

escape_latex <- function(x) {
  x <- gsub("\\\\", "\\\\textbackslash{}", x)
  x <- gsub("([%&_#{}])", "\\\\\\1", x, perl = TRUE)
  x
}

pdf_table_requests <- function(df, totals_row) {
  cols <- names(df)
  header <- paste0(
    "\\rowcolor{tableheader} ",
    paste(sprintf("\\textcolor{white}{\\textbf{%s}}", escape_latex(cols)), collapse = " & "),
    " \\\\ \\hline"
  )

  rows <- apply(df, 1, function(r) {
    paste(escape_latex(as.character(r)), collapse = " & ")
  })

  totals_vals <- escape_latex(as.character(df[totals_row, ]))
  rows[totals_row] <- paste0(
    "\\rowcolor{tabletotal} ",
    paste(sprintf("\\textcolor{white}{\\textbf{%s}}", totals_vals), collapse = " & ")
  )

  rows <- paste0(rows, " \\\\ \\hline")
  table_body <- paste(c(header, rows), collapse = "\n")

  align <- c(">{\\raggedright\\arraybackslash}X", rep("r", ncol(df) - 1))
  align_spec <- paste(align, collapse = " ")

  paste0(
    "\\begin{tabularx}{\\linewidth}{", align_spec, "}\n",
    table_body,
    "\n\\end{tabularx}"
  )
}

table_requests <- function(df, totals_row) {
  if (knitr::is_latex_output()) {
    cat(knitr::asis_output(pdf_table_requests(df, totals_row)))
  } else {
    {
      tbl <- kable(
        df,
        format = "html",
        caption = NULL,
        format.args = list(big.mark = ","),
        align = c("l", rep("r", ncol(df) - 1))
      ) |>
        kable_styling(
          bootstrap_options = c("striped", "hover", "condensed"),
          full_width = TRUE,
          position = "left"
        ) |>
        row_spec(0, bold = TRUE, color = "white", background = "#011F5B") |>
        row_spec(totals_row, bold = TRUE, background = "#366092", color = "white")

      for (i in seq_len(ncol(df))) {
        if (i == 1) {
          tbl <- column_spec(tbl, i, bold = TRUE, border_left = TRUE, border_right = TRUE)
        } else {
          tbl <- column_spec(tbl, i, border_left = TRUE, border_right = TRUE)
        }
      }
      tbl
    }
  }
}

pdf_table_compliance <- function(table_data) {
  cols <- c("Compliance Tier", "Cases", "% of Type")
  header <- paste0(
    "\\rowcolor{tableheader} ",
    paste(sprintf("\\textcolor{white}{\\textbf{%s}}", escape_latex(cols)), collapse = " & "),
    " \\\\ \\hline"
  )

  rows <- c()
  for (ct in unique(table_data$`Case Type`)) {
    rows <- c(rows, paste0("\\multicolumn{3}{l}{\\textbf{", escape_latex(ct), "}} \\\\ \\hline"))
    subrows <- table_data |>
      dplyr::filter(`Case Type` == ct) |>
      dplyr::select(`Compliance Tier`, Cases, `% of Type`)
    subrows <- apply(subrows, 1, function(r) paste(escape_latex(as.character(r)), collapse = " & "))
    rows <- c(rows, subrows)
  }

  rows <- paste0(rows, " \\\\ \\hline")
  table_body <- paste(c(header, rows), collapse = "\n")

  paste0(
    "\\begin{tabularx}{\\linewidth}{>{\\raggedright\\arraybackslash}X r r}\n",
    table_body,
    "\n\\end{tabularx}"
  )
}

table_compliance <- function(table_data, group_counts) {
  if (knitr::is_latex_output()) {
    cat(knitr::asis_output(pdf_table_compliance(table_data)))
  } else {
    kable(
      table_data |>
        dplyr::select(
          "Compliance Tier" = `Compliance Tier`,
          "Cases" = Cases,
          "% of Type" = `% of Type`
        ),
      format = "html",
      format.args = list(big.mark = ","),
      caption = NULL
    ) |>
      kable_styling(
        bootstrap_options = c("striped", "hover", "condensed"),
        full_width = TRUE,
        position = "left"
      ) |>
      row_spec(0, bold = TRUE, color = "white", background = "#011F5B") |>
      column_spec(1, border_left = TRUE, border_right = TRUE) |>
      column_spec(2, border_left = TRUE, border_right = TRUE) |>
      column_spec(3, border_left = TRUE, border_right = TRUE) |>
      group_rows(
        index = setNames(group_counts$n, group_counts$`Case Type`),
        bold = TRUE
      )
  }
}

pdf_table_refs <- function(df) {
  cols <- names(df)
  header <- paste0(
    "\\rowcolor{tableheader} ",
    paste(sprintf("\\textcolor{white}{\\textbf{%s}}", escape_latex(cols)), collapse = " & "),
    " \\\\ \\hline"
  )

  rows <- apply(df, 1, function(r) {
    paste(escape_latex(as.character(r)), collapse = " & ")
  })

  rows <- paste0(rows, " \\\\ \\hline")
  table_body <- paste(c(header, rows), collapse = "\n")

  paste0(
    "\\begin{tabularx}{\\linewidth}{>{\\raggedright\\arraybackslash}X>{\\raggedright\\arraybackslash}X>{\\raggedright\\arraybackslash}X}\n",
    table_body,
    "\n\\end{tabularx}"
  )
}

table_refs <- function(df) {
  if (knitr::is_latex_output()) {
    cat(knitr::asis_output(pdf_table_refs(df)))
  } else {
    kable(df, format = "html", caption = NULL) |>
      kable_styling(
        bootstrap_options = c("striped", "hover"),
        full_width = TRUE,
        position = "left"
      ) |>
      row_spec(0, bold = TRUE, color = "white", background = "#011F5B") |>
      column_spec(1, bold = TRUE)
  }
}
