# =============================================================================
# build_data.R
# =============================================================================
#
# PURPOSE:
#   Run this script once each time raw Salesforce data is refreshed.
#   It processes the raw CSV, runs all analyses for each period type,
#   and saves a single reports.rds file that the bookdown chapters load.
#
#   Raw CSV files never need to enter the bookdown project — only reports.rds
#   is used during rendering, and it contains only aggregated summaries
#   (counts and percentages), not individual-level records.
#
# USAGE:
#   1. Export fresh CSV from Salesforce and note its path
#   2. Update RAW_CSV_PATH below to point to it
#   3. Update PERIOD_* values for the current reporting cycle
#   4. Run: source("build_data.R")
#   5. Then render: source("render_monthly.R") (or weekly / quarterly)
#
# =============================================================================


# -----------------------------------------------------------------------------
# CONFIGURE — update these each reporting cycle
# -----------------------------------------------------------------------------

# Path to the raw Salesforce flex question export (stays outside the project)
RAW_CSV_PATH <- "/Users/masongarcera/Downloads/R Project/report1771445946364.csv"

# Reporting periods to build — adjust as needed
PERIOD_MONTHLY   <- "2026-01"   # format: YYYY-MM
PERIOD_QUARTERLY <- "2026-Q1"   # format: YYYY-Q#
PERIOD_WEEKLY    <- "2026-W04"  # format: YYYY-W##

# Mapping file paths (inside the project, gitignored)
COL_MAP_PATH <- "data/mapping/fq_col_map.csv"
SLA_MAP_PATH <- "data/mapping/SLA_Compliance_Map.xlsx"

# Output path for the pre-computed report object
OUTPUT_RDS <- "data/processed/reports.rds"


# -----------------------------------------------------------------------------
# LOAD DEPENDENCIES
# -----------------------------------------------------------------------------

library(data.table)
library(purrr)
library(readxl)

source("R/SR_FQ_Reshape.R")
source("R/SR_Report_Framework.R")


# -----------------------------------------------------------------------------
# STEP 1: Reshape and enrich the raw data
# -----------------------------------------------------------------------------

message("Step 1: Reshaping raw data...")
df_wide <- reshape_flex_data(RAW_CSV_PATH, COL_MAP_PATH)

message("Step 2: Assigning compliance levels...")
df_wide <- assign_compliance(df_wide, SLA_MAP_PATH)

message(sprintf("  Total records loaded: %s", format(nrow(df_wide), big.mark = ",")))
message(sprintf("  Case types found:     %s", paste(sort(unique(df_wide$wo_tc)), collapse = ", ")))


# -----------------------------------------------------------------------------
# STEP 2: Build reports for each period type
# -----------------------------------------------------------------------------

message("Step 3: Building monthly report  (", PERIOD_MONTHLY, ")...")
report_monthly <- run_report(filter_period(df_wide, "monthly", PERIOD_MONTHLY))

message("Step 4: Building quarterly report (", PERIOD_QUARTERLY, ")...")
report_quarterly <- run_report(filter_period(df_wide, "quarterly", PERIOD_QUARTERLY))

message("Step 5: Building weekly report   (", PERIOD_WEEKLY, ")...")
report_weekly <- run_report(filter_period(df_wide, "weekly", PERIOD_WEEKLY))

message("Step 6: Building all-data report (no period filter)...")
report_all <- run_report(df_wide)


# -----------------------------------------------------------------------------
# STEP 3: Bundle and save
# -----------------------------------------------------------------------------

reports <- list(
  monthly   = report_monthly,
  quarterly = report_quarterly,
  weekly    = report_weekly,
  all       = report_all,

  # Store period labels so bookdown can display them in narrative text
  periods = list(
    monthly   = PERIOD_MONTHLY,
    quarterly = PERIOD_QUARTERLY,
    weekly    = PERIOD_WEEKLY,
    all       = "ALL"
  )
)

if (!dir.exists(dirname(OUTPUT_RDS))) dir.create(dirname(OUTPUT_RDS), recursive = TRUE)
saveRDS(reports, OUTPUT_RDS)

message("Done. Saved to: ", OUTPUT_RDS)
message("Next: run render_monthly.R, render_weekly.R, or render_quarterly.R")
