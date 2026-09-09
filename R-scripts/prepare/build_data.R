# =============================================================================
# build_data.R
# =============================================================================
#
# PURPOSE:
#   Run this script once each time raw Salesforce data is refreshed.
#   It processes the raw CSV, runs all analyses for each period type,
#   and saves a single reports.rds file that the bookdown chapters load.
#
#   Raw CSV files never enter the bookdown project. Two processed artifacts do:
#   reports.rds, which holds only aggregated summaries (counts and percentages),
#   and wide.parquet, which the Bed Availability, Shelter Placements and Shift
#   Performance chapters read directly and which holds one row per work order.
#   Identifying fields are stripped from it in step 2a below, so no name, phone
#   number or street address reaches disk. Both files live under data/processed/,
#   which is gitignored and never committed.
#
# USAGE:
#   1. Export fresh CSVs from Salesforce (one per quarter) and note their paths
#   2. Update R-scripts/utils/mainconfig.R with RAW_CSV_PATHS and period values
#   3. Run: source("R-scripts/prepare/build_data.R")
#   4. Then render: source("R-scripts/cadence/render_monthly.R") (or weekly / quarterly)
#
# =============================================================================


# -----------------------------------------------------------------------------
# LOAD DEPENDENCIES
# -----------------------------------------------------------------------------

library(data.table)
library(purrr)
library(readxl)
library(here)
library(arrow)

source(here("R-scripts", "utils", "mainconfig.R"))
source(here("R-scripts", "utils", "SR_FQ_Reshape.R"))
source(here("R-scripts", "utils", "filter_period.R"))
source(here("R-scripts", "utils", "bed_availability.R"))
source(here("R-scripts", "utils", "SR_Report_Framework.R"))


# -----------------------------------------------------------------------------
# STEP 1: Reshape and enrich the raw data
# -----------------------------------------------------------------------------

message("Step 1: Reshaping raw data...")
df_wide <- reshape_flex_data(RAW_CSV_PATHS, COL_MAP_PATH)

message("Step 2: Assigning compliance levels...")
df_wide <- assign_compliance(df_wide, SLA_MAP_PATH)

# -----------------------------------------------------------------------------
# STEP 2a: Strip identifying fields before anything is written to disk
# -----------------------------------------------------------------------------
# The slim export carried one question. The full quarterly exports carry 47, and
# among them are names, phone numbers and street addresses — on roughly 91% of
# records. Nothing downstream reads these, so they are dropped here rather than
# travelling into wide.parquet, which the report chapters load at render time.
# Demographic and categorical fields stay: gender, age, language, household
# makeup and counts, and current_location, which is a 42-value picklist.

# Direct identifiers: a person, a way to contact them, or where they are.
PII_COLUMNS <- c(
  "client_firstname", "client_lastname", "client_name", "client_phone_num",
  "senior_firstname", "senior_lastname", "senior_phonenumber",
  "arrival_contact",                                   # 65% phone numbers
  "pickup_address", "destination_address", "cross_streets"
)

# Free text, dropped because incidental identifiers collect there rather than
# because the field itself identifies anyone. Reversible: if either becomes
# analytically necessary, move it out of this vector.
FREE_TEXT_COLUMNS <- c("request_nature", "caller_relationship")

drop_cols <- intersect(c(PII_COLUMNS, FREE_TEXT_COLUMNS), names(df_wide))
if (length(drop_cols)) {
  df_wide[, (drop_cols) := NULL]
  message(sprintf("  Dropped %d identifying/free-text column(s): %s",
                  length(drop_cols), paste(drop_cols, collapse = ", ")))
}

message(sprintf("  Total records loaded: %s", format(nrow(df_wide), big.mark = ",")))
message(sprintf("  Case types found:     %s", paste(sort(unique(df_wide$wo_tc)), collapse = ", ")))

message("Step 2b: Loading DFSS bed availability data...")
bed_availability_dt <- read_bed_availability_data(BED_AVAILABILITY_CSV_PATH)
if (!is.null(bed_availability_dt)) {
  message(sprintf("  Bed availability rows loaded: %s", format(nrow(bed_availability_dt), big.mark = ",")))
  message(sprintf("  Bed availability date range: %s to %s", min(bed_availability_dt$date), max(bed_availability_dt$date)))
}

# Save wide dataset as parquet for downstream analysis (comparison, modeling)
parquet_path <- here("data", "processed", "wide.parquet")
if (!dir.exists(dirname(parquet_path))) dir.create(dirname(parquet_path), recursive = TRUE)
arrow::write_parquet(df_wide, parquet_path)
message("  Wide dataset saved to: ", parquet_path)


# -----------------------------------------------------------------------------
# STEP 2: Build reports for each period type
# -----------------------------------------------------------------------------

message("Step 3: Building monthly report  (", get_period_label("monthly", REPORT_PERIOD_MONTHLY, REPORT_YEAR), ")...")
report_monthly <- run_report(filter_by_period(df_wide, "monthly", REPORT_PERIOD_MONTHLY, REPORT_YEAR))
report_monthly$bed_availability <- summarize_bed_availability(
  bed_availability_dt,
  report_type = "monthly",
  report_period = REPORT_PERIOD_MONTHLY,
  report_year = REPORT_YEAR
)

message("Step 4: Building quarterly report (", get_period_label("quarterly", REPORT_PERIOD_QUARTERLY, REPORT_YEAR), ")...")
report_quarterly <- run_report(filter_by_period(df_wide, "quarterly", REPORT_PERIOD_QUARTERLY, REPORT_YEAR))
report_quarterly$bed_availability <- summarize_bed_availability(
  bed_availability_dt,
  report_type = "quarterly",
  report_period = REPORT_PERIOD_QUARTERLY,
  report_year = REPORT_YEAR
)

message("Step 5: Building weekly report   (", get_period_label("weekly", REPORT_PERIOD_WEEKLY, REPORT_YEAR), ")...")
report_weekly <- run_report(filter_by_period(df_wide, "weekly", REPORT_PERIOD_WEEKLY, REPORT_YEAR))
report_weekly$bed_availability <- summarize_bed_availability(
  bed_availability_dt,
  report_type = "weekly",
  report_period = REPORT_PERIOD_WEEKLY,
  report_year = REPORT_YEAR
)

message("Step 6: Building all-data report (no period filter)...")
report_all <- run_report(df_wide)
report_all$bed_availability <- summarize_bed_availability(
  bed_availability_dt,
  report_type = "all"
)


# -----------------------------------------------------------------------------
# STEP 3: Bundle and save
# -----------------------------------------------------------------------------

reports <- list(
  monthly   = report_monthly,
  quarterly = report_quarterly,
  weekly    = report_weekly,
  all       = report_all,

  # Store period metadata so bookdown can display labels in narrative text
  periods = list(
    monthly   = list(type = "monthly",   period = REPORT_PERIOD_MONTHLY,   year = REPORT_YEAR),
    quarterly = list(type = "quarterly", period = REPORT_PERIOD_QUARTERLY, year = REPORT_YEAR),
    weekly    = list(type = "weekly",    period = REPORT_PERIOD_WEEKLY,    year = REPORT_YEAR),
    all       = list(type = "all")
  )
)

if (!dir.exists(dirname(OUTPUT_RDS))) dir.create(dirname(OUTPUT_RDS), recursive = TRUE)
saveRDS(reports, OUTPUT_RDS)


# -----------------------------------------------------------------------------
# STEP 4: Archive period reports for comparison layer
# -----------------------------------------------------------------------------

archive_dir <- here("data", "processed", "periods")
if (!dir.exists(archive_dir)) dir.create(archive_dir, recursive = TRUE)

saveRDS(report_monthly,   file.path(archive_dir, sprintf("monthly_%d_%02d.rds",   REPORT_YEAR, REPORT_PERIOD_MONTHLY)))
saveRDS(report_quarterly,  file.path(archive_dir, sprintf("quarterly_%d_%d.rds",   REPORT_YEAR, REPORT_PERIOD_QUARTERLY)))
saveRDS(report_weekly,     file.path(archive_dir, sprintf("weekly_%d_%02d.rds",    REPORT_YEAR, REPORT_PERIOD_WEEKLY)))

message("  Period reports archived to: ", archive_dir)

message("Done. Saved to: ", OUTPUT_RDS)
message("Next: run R-scripts/cadence/render_monthly.R, R-scripts/cadence/render_weekly.R, or R-scripts/cadence/render_quarterly.R")
