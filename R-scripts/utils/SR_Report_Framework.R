# =============================================================================
# SR Reporting Framework
# =============================================================================
#
# PURPOSE:
#   Generates service request report summaries from the wide dataset.
#   Produces aggregated counts and percentages — no individual-level
#   records leave this layer.
#
# STRUCTURE:
#   Section 1: Utilities          — shared helpers
#   Section 2: Analysis Functions — the two summaries used by the report
#   Section 3: Compliance         — SLA level assignment
#   Section 4: Orchestrator       — run_report() ties everything together
#
# HOW TO EXTEND:
#   Write a new function → add it to the `analyses` list in run_report()
#
# =============================================================================

library(data.table)
library(purrr)


# =============================================================================
# SECTION 1: UTILITIES
# =============================================================================

#' Count rows by grouping columns, sorted descending
count_by <- function(dt, by_cols) {
  dt[, .N, by = by_cols][order(-N)]
}

#' Coerce created_date (and end_date if present) to Date safely
parse_dates <- function(dt) {
  dt <- copy(dt)
  parse_any <- function(x) {
    if (inherits(x, "Date")) return(x)
    out <- as.Date(x, format = "%m/%d/%Y")
    if (all(is.na(out))) out <- as.Date(x, format = "%m/%d/%y")
    if (all(is.na(out))) out <- as.Date(x)
    out
  }
  dt[, created_date := parse_any(created_date)]
  if ("end_date" %in% names(dt)) dt[, end_date := parse_any(end_date)]
  return(dt)
}


# =============================================================================
# SECTION 2: ANALYSIS FUNCTIONS
# =============================================================================

#' Demand volume by case type and status
#' Used by: Ch 1 — Month At A Glance (summary table + bar chart)
default_demand_by_type_status <- function(df) {
  result <- count_by(df, c("wo_tc", "status"))
  result[, pct := round(N / sum(N) * 100, 1), by = wo_tc]
  result
}

#' Compliance summary by case type
#' Used by: Ch 2 — Compliance (mix chart + summary table)
default_compliance_summary <- function(df) {
  if (!"compliance_level" %in% names(df)) return(NULL)
  result <- count_by(df, c("wo_tc", "compliance_level"))
  result[, pct := round(N / sum(N) * 100, 1), by = wo_tc]
  result
}


# =============================================================================
# SECTION 3: COMPLIANCE LEVEL ASSIGNMENT
# =============================================================================
# Reads the SLA compliance map and assigns a compliance_level to each record
# based on its wo_tc and age.
#
# The map file has three columns:
#   wo_tc            — case type code
#   compliance_level — label for the tier
#   Age_Calc         — R expression using 'age' (in days)
# =============================================================================

assign_compliance <- function(df_wide, sla_map_path) {
  library(readxl)

  if (!file.exists(sla_map_path)) stop("SLA map not found: ", sla_map_path)

  sla_map <- as.data.table(read_xlsx(sla_map_path))
  df_wide[, age := as.numeric(age)]
  df_wide[, compliance_level := NA_character_]

  for (tc in unique(sla_map$wo_tc)) {
    rules <- sla_map[wo_tc == tc]
    for (i in seq_len(nrow(rules))) {
      df_wide[
        wo_tc == tc & is.na(compliance_level) & eval(parse(text = rules$Age_Calc[i])),
        compliance_level := rules$compliance_level[i]
      ]
    }
  }

  return(df_wide)
}


# =============================================================================
# SECTION 4: ORCHESTRATOR
# =============================================================================

#' Run the full report
#'
#' @param df_wide  The wide-format data.table (output of reshape_flex_data)
#' @return A named list: $overall contains named data.tables of each analysis
run_report <- function(df_wide) {

  analyses <- list(
    demand_by_type_status = default_demand_by_type_status,
    compliance_summary    = default_compliance_summary
  )

  overall <- map(analyses, function(fn) {
    tryCatch(fn(df_wide), error = function(e) {
      warning("Analysis failed: ", e$message)
      NULL
    })
  })

  list(overall = compact(overall))
}
