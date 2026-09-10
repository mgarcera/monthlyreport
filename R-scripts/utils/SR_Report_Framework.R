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

#' Normalize primary-client sex values into reportable categories
normalize_primary_client_sex <- function(x) {
  x <- ifelse(is.na(x), "", trimws(as.character(x)))

  vapply(x, function(value) {
    if (!nzchar(value)) return(NA_character_)

    parts <- strsplit(toupper(value), "\\s*\\|\\s*")[[1]]
    parts <- trimws(parts)
    parts <- parts[nzchar(parts)]

    mapped <- vapply(parts, function(part) {
      part <- gsub("[^A-Z ]", " ", part)
      part <- gsub("\\s+", " ", trimws(part))

      if (part %in% c("MALE", "M", "MAN")) return("Male")
      if (part %in% c("FEMALE", "F", "WOMAN")) return("Female")
      if (part %in% c("UNKNOWN", "UNK", "N A", "NA", "NOT SURE")) return("Unknown")
      if (grepl("FEMALE", part, fixed = TRUE)) return("Female")
      if (grepl("MALE", part, fixed = TRUE) && !grepl("FEMALE", part, fixed = TRUE)) return("Male")
      if (grepl("UNKNOWN|UNK|NOT SURE|NO ANSWER", part)) return("Unknown")

      "Review"
    }, character(1))

    mapped <- unique(mapped)
    mapped <- mapped[!is.na(mapped)]

    if (length(mapped) == 0) return(NA_character_)
    if (all(mapped == "Unknown")) return("Unknown / Other")
    if (length(mapped) == 1 && mapped %in% c("Male", "Female")) return(mapped)

    "Unknown / Other"
  }, character(1))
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
  # Closed cases only (Sep 10 2026). An in-progress case has no closure to measure; scoring it by
  # its age so far counted every open request as non-compliant and put the August 2026 book at
  # 86.8% non-compliant for shelter when, among CLOSED shelter requests, 78.4% had missed the
  # standard and 21.6% had met it.
  # Open cases are counted separately in default_open_summary, so the reader sees both numbers
  # and neither pretends to be the other. The data map defines compliance the same way.
  closed <- if ("status" %in% names(df)) df[status != "In Progress"] else df
  result <- count_by(closed, c("wo_tc", "compliance_level"))
  result[, pct := round(N / sum(N) * 100, 1), by = wo_tc]
  result
}

#' Still-open cases by type: how many of the period's requests had no closure at the data pull,
#' and what share of the type that is. Companion to the compliance summary, never folded into it.
default_open_summary <- function(df) {
  if (!"status" %in% names(df)) return(NULL)
  df[, .(
    open_n = sum(status == "In Progress"),
    total_n = .N,
    open_pct = round(100 * mean(status == "In Progress"), 1)
  ), by = wo_tc][order(-total_n)]
}

#' Primary-client sex summary by case type
#' Used by: Quarterly Demographics
default_primary_client_sex_summary <- function(df) {
  if (!any(c("client_gender", "senior_gender") %in% names(df))) return(NULL)

  client_gender <- if ("client_gender" %in% names(df)) as.character(df$client_gender) else rep(NA_character_, nrow(df))
  senior_gender <- if ("senior_gender" %in% names(df)) as.character(df$senior_gender) else rep(NA_character_, nrow(df))

  primary_source <- ifelse(
    !is.na(client_gender) & trimws(client_gender) != "",
    client_gender,
    ifelse(!is.na(senior_gender) & trimws(senior_gender) != "", senior_gender, NA_character_)
  )

  sex_summary_dt <- data.table(
    wo_tc = df$wo_tc,
    primary_client_sex = normalize_primary_client_sex(primary_source)
  )

  sex_summary_dt[is.na(primary_client_sex), primary_client_sex := "Not Captured"]

  result <- count_by(sex_summary_dt, c("wo_tc", "primary_client_sex"))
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
    compliance_summary    = default_compliance_summary,
    open_summary          = default_open_summary,
    primary_client_sex_summary = default_primary_client_sex_summary
  )

  overall <- map(analyses, function(fn) {
    tryCatch(fn(df_wide), error = function(e) {
      warning("Analysis failed: ", e$message)
      NULL
    })
  })

  list(overall = compact(overall))
}
