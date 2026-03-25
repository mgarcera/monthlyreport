# =============================================================================
# run_input_effects.R
# S.T.A.R. Program - Input Effects Analysis Orchestrator
# =============================================================================
#
# PURPOSE:
#   Loads archived period reports and external input datasets (staffing,
#   weather, bed availability), builds a joined modeling dataset, and runs
#   descriptive and regression analyses. Saves to data/processed/input_effects.rds.
#
# USAGE:
#   source("R-scripts/analysis/run_input_effects.R")
#
# PREREQUISITES:
#   - build_data.R must have run at least once (to create period archives)
#   - Input CSVs should exist in data/inputs/ (analysis proceeds with whatever is available)
#   - R-scripts/utils/mainconfig.R must be current
#
# =============================================================================

library(data.table)
library(purrr)
library(here)

source(here("R-scripts", "utils", "mainconfig.R"))
source(here("R-scripts", "utils", "filter_period.R"))
source(here("R-scripts", "utils", "period_comparison.R"))  # for load_period_archive()
source(here("R-scripts", "utils", "input_effects.R"))


# -----------------------------------------------------------------------------
# STEP 1: Load archived period reports
# -----------------------------------------------------------------------------

message("Step 1: Loading archived monthly reports...")
period_reports <- load_period_archive("monthly", REPORT_YEAR)

if (length(period_reports) == 0) {
  stop("No archived monthly reports found. Run build_data.R first.")
}


# -----------------------------------------------------------------------------
# STEP 2: Load and aggregate input data
# -----------------------------------------------------------------------------

message("Step 2: Loading input datasets...")
inputs <- load_input_data()
inputs_monthly <- aggregate_inputs_monthly(inputs)

message("  Monthly input records: ", nrow(inputs_monthly))


# -----------------------------------------------------------------------------
# STEP 3: Build model dataset
# -----------------------------------------------------------------------------

message("Step 3: Building model dataset...")
model_dt <- build_model_dataset(period_reports, inputs_monthly)

message("  Model dataset: ", nrow(model_dt), " rows x ", ncol(model_dt), " columns")
if (nrow(model_dt) > 0) {
  message("  Case types: ", paste(unique(model_dt$wo_tc), collapse = ", "))
  message("  Months covered: ", length(unique(paste(model_dt$year, model_dt$month))))
}


# -----------------------------------------------------------------------------
# STEP 4: Run analyses
# -----------------------------------------------------------------------------

message("Step 4: Running analyses...")

# Descriptive
input_summary <- summarize_inputs(inputs_monthly)
correlation <- if (nrow(model_dt) >= 3) compute_correlations(model_dt) else NULL

# Models (will return NULL if insufficient data)
compliance_model <- fit_compliance_model(model_dt)
demand_model     <- fit_demand_model(model_dt)
aging_model      <- fit_aging_model(model_dt)


# -----------------------------------------------------------------------------
# STEP 5: Save
# -----------------------------------------------------------------------------

results <- list(
  model_dataset    = model_dt,
  input_summary    = input_summary,
  correlation      = correlation,

  compliance_model = compliance_model,
  demand_model     = demand_model,
  aging_model      = aging_model,

  compliance_coefs = tidy_model(compliance_model),
  demand_coefs     = tidy_model(demand_model),
  aging_coefs      = tidy_model(aging_model),

  metadata = list(
    n_months    = length(period_reports),
    months      = names(period_reports),
    input_files = list(
      staffing = !is.null(inputs$staffing),
      weather  = !is.null(inputs$weather),
      beds     = !is.null(inputs$beds)
    ),
    built_at = Sys.time()
  )
)

output_path <- here("data", "processed", "input_effects.rds")
if (!dir.exists(dirname(output_path))) dir.create(dirname(output_path), recursive = TRUE)
saveRDS(results, output_path)

message("Done. Saved to: ", output_path)
