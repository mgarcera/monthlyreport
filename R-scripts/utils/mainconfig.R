# =============================================================================
# mainconfig.R — Single source of truth for reporting cycle configuration
# =============================================================================
# Update this file each reporting cycle. All other scripts read from here.
#
# USAGE:
#   source(here("R-scripts", "utils", "mainconfig.R"))   # from build_data.R and render_*.R scripts
#
# WHAT TO UPDATE EACH CYCLE:
#   1. REPORT_YEAR           — if the year changes
#   2. REPORT_PERIOD_*       — bump the period number for the current cycle
#   3. RAW_CSV_PATH          — point to the new Salesforce export
# =============================================================================

library(here)

# --- Project root (auto-detected from .git / .Rproj / .here) ----------------
# All paths below are built from here(). Scripts can be run from any directory.
PROJECT_ROOT <- here::here()


# --- Reporting year (shared across all period types) -------------------------
REPORT_YEAR <- 2026


# --- Period values (numeric) -------------------------------------------------
# Monthly:    1-12 (month number)
# Quarterly:  1-4  (quarter number)
# Weekly:     1-53 (ISO week number)
# Yearly:     NULL (uses REPORT_YEAR only)
REPORT_PERIOD_MONTHLY   <- 9
REPORT_PERIOD_QUARTERLY <- 3
REPORT_PERIOD_WEEKLY    <- 10


# --- File paths --------------------------------------------------------------
# Raw Salesforce flex question exports, one per quarter, listed oldest first.
# Add the next quarter's file to the end of this vector each cycle; where two
# exports carry the same work order, the file listed LAST wins.
RAW_CSV_PATHS <- c(
  here("current csvs", "Q1.csv"),   # 2026-01-01 .. 2026-03-31
  here("current csvs", "Q2.csv"),   # 2026-04-01 .. 2026-06-30
  here("current csvs", "Q3.csv")    # 2026-07-01 .. 2026-10-01 (quarter closed; 41 question types, up from 25 in Q2 — household + mobility added Sep 11, all 41 present in fq_col_map.csv)
)

# Legacy alias. reshape_flex_data() and readr::read_csv() both accept a vector,
# so the older scripts that still reference RAW_CSV_PATH keep working.
RAW_CSV_PATH <- RAW_CSV_PATHS

# Raw DFSS shelter bed availability export used for bed-pressure summaries.
BED_AVAILABILITY_CSV_PATH <- here("current csvs", "DFSS_Shelter_Bed_Availability_20261006.csv")

# Mapping files (inside the project)
COL_MAP_PATH <- here("data", "mapping", "fq_col_map.csv")
SLA_MAP_PATH <- here("data", "mapping", "SLA_Compliance_Map.xlsx")

# Output path for the pre-computed report object
OUTPUT_RDS   <- here("data", "processed", "reports.rds")
