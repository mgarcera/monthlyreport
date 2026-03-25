# =============================================================================
# run_comparison.R
# S.T.A.R. Program - Period-over-Period Comparison Orchestrator
# =============================================================================
#
# PURPOSE:
#   Loads archived period reports (produced by build_data.R) and computes
#   period-over-period comparison tables and multi-period trends.
#   Saves results to data/processed/comparison.rds.
#
# USAGE:
#   source("R-scripts/analysis/run_comparison.R")
#
# PREREQUISITES:
#   - build_data.R must have run at least once (to create period archives)
#   - R-scripts/utils/mainconfig.R must be current
#
# =============================================================================

library(data.table)
library(purrr)
library(tibble)
library(here)

source(here("R-scripts", "utils", "mainconfig.R"))
source(here("R-scripts", "utils", "filter_period.R"))
source(here("R-scripts", "utils", "period_comparison.R"))


# -----------------------------------------------------------------------------
# STEP 1: Load archived period reports
# -----------------------------------------------------------------------------

message("Step 1: Loading archived monthly reports...")
monthly_archives <- load_period_archive("monthly", REPORT_YEAR)

if (length(monthly_archives) == 0) {
  stop("No archived monthly reports found. Run build_data.R first.")
}


# -----------------------------------------------------------------------------
# STEP 2: Current vs. prior month comparison
# -----------------------------------------------------------------------------

current_label <- get_period_label("monthly", REPORT_PERIOD_MONTHLY, REPORT_YEAR)

# Get the prior period
prior <- get_prior_period("monthly", REPORT_PERIOD_MONTHLY, REPORT_YEAR)
prior_label <- get_period_label("monthly", prior$report_period, prior$report_year)

# Check if both periods exist in the archive
if (!current_label %in% names(monthly_archives)) {
  message("Current period (", current_label, ") not found in archive. ",
          "Run build_data.R for this period first.")
  monthly_comparison <- NULL
} else if (!prior_label %in% names(monthly_archives)) {
  # Prior period may be in a different year's archive
  prior_archives <- if (prior$report_year != REPORT_YEAR) {
    load_period_archive("monthly", prior$report_year)
  } else {
    monthly_archives
  }

  if (prior_label %in% names(prior_archives)) {
    message("Step 2: Comparing ", current_label, " vs. ", prior_label, "...")
    monthly_comparison <- compare_two_periods(
      monthly_archives[[current_label]],
      prior_archives[[prior_label]],
      current_label, prior_label
    )
  } else {
    message("Prior period (", prior_label, ") not found in archive. ",
            "Skipping two-period comparison.")
    monthly_comparison <- NULL
  }
} else {
  message("Step 2: Comparing ", current_label, " vs. ", prior_label, "...")
  monthly_comparison <- compare_two_periods(
    monthly_archives[[current_label]],
    monthly_archives[[prior_label]],
    current_label, prior_label
  )
}


# -----------------------------------------------------------------------------
# STEP 3: Multi-period trend (all available months)
# -----------------------------------------------------------------------------

message("Step 3: Building multi-period trend...")
monthly_trend <- build_trend(monthly_archives)


# -----------------------------------------------------------------------------
# STEP 4: Save
# -----------------------------------------------------------------------------

comparison <- list(
  monthly_comparison = monthly_comparison,
  monthly_trend      = monthly_trend,
  metadata = list(
    current_period = list(type = "monthly", period = REPORT_PERIOD_MONTHLY, year = REPORT_YEAR),
    prior_period   = prior,
    trend_periods  = names(monthly_archives),
    built_at       = Sys.time()
  )
)

output_path <- here("data", "processed", "comparison.rds")
if (!dir.exists(dirname(output_path))) dir.create(dirname(output_path), recursive = TRUE)
saveRDS(comparison, output_path)

message("Done. Saved to: ", output_path)
