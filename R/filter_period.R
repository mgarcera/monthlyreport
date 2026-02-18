# ============================================================================
# filter_period.R
# S.T.A.R. Program Reporting - Period Filtering
# ============================================================================
# Purpose: Filter full dataset to specific reporting periods
# Source this AFTER Reshape.R and BEFORE run_report()
#
# Integration point in Framework.R:
#   df_wide <- reshape_flex_data(...)
#   df_wide <- assign_compliance(...)
#   df_wide <- filter_by_period(...)
#   report  <- run_report(df_wide)
#
# NOTE: Parameters use rpt_ prefix to avoid conflicts with lubridate functions
#       (year, period are both lubridate function names)
# ============================================================================

library(data.table)
library(lubridate)

# ============================================================================
# MAIN FILTERING FUNCTION
# ============================================================================

filter_by_period <- function(dt, 
                             rpt_type, 
                             rpt_period, 
                             rpt_year = 2026,
                             date_col = "created_date") {
  
  # Validate inputs
  valid_types <- c("monthly", "quarterly", "semi", "annual")
  if (!rpt_type %in% valid_types) {
    stop("rpt_type must be one of: ", paste(valid_types, collapse = ", "))
  }
  
  # Ensure date column exists
  if (!date_col %in% names(dt)) {
    stop("Date column '", date_col, "' not found in data")
  }
  
  # Work on a copy to avoid modifying original
  dt <- copy(dt)
  
  # Ensure date column is Date type (handle both Date and character)
  if (!inherits(dt[[date_col]], "Date")) {
    dt[, (date_col) := as.Date(get(date_col),format = "%m/%d/%Y")]
  }
  
  # Store original count for logging
  n_original <- nrow(dt)
  
  # Apply filter based on report type
  filtered <- switch(rpt_type,
                     
                     "monthly" = {
                       if (!rpt_period %in% 1:12) stop("For monthly reports, rpt_period must be 1-12")
                       dt[lubridate::year(get(date_col)) == rpt_year & 
                            lubridate::month(get(date_col)) == rpt_period]
                     },
                     
                     "quarterly" = {
                       if (!rpt_period %in% 1:4) stop("For quarterly reports, rpt_period must be 1-4")
                       start_month <- (rpt_period - 1) * 3 + 1
                       end_month <- rpt_period * 3
                       dt[lubridate::year(get(date_col)) == rpt_year & 
                            lubridate::month(get(date_col)) >= start_month & 
                            lubridate::month(get(date_col)) <= end_month]
                     },
                     
                     "semi" = {
                       if (!rpt_period %in% 1:2) stop("For semi-annual reports, rpt_period must be 1 (H1) or 2 (H2)")
                       if (rpt_period == 1) {
                         dt[lubridate::year(get(date_col)) == rpt_year & 
                              lubridate::month(get(date_col)) <= 6]
                       } else {
                         dt[lubridate::year(get(date_col)) == rpt_year & 
                              lubridate::month(get(date_col)) >= 7]
                       }
                     },
                     
                     "annual" = {
                       dt[lubridate::year(get(date_col)) == rpt_year]
                     }
  )
  
  # Log filtering results
  message(sprintf("Filtered to %s %s: %d records (from %d total)",
                  get_period_label(rpt_type, rpt_period, rpt_year),
                  rpt_year,
                  nrow(filtered),
                  n_original))
  
  return(filtered)
}

# ============================================================================
# PERIOD LABEL FUNCTIONS
# ============================================================================

get_period_label <- function(rpt_type, rpt_period, rpt_year = 2026) {
  
  month_names <- c("January", "February", "March", "April", "May", "June",
                   "July", "August", "September", "October", "November", "December")
  
  switch(rpt_type,
         "monthly"   = month_names[rpt_period],
         "quarterly" = paste0("Q", rpt_period),
         "semi"      = paste0("H", rpt_period),
         "annual"    = "Annual"
  )
}

get_folder_name <- function(rpt_type, rpt_period, rpt_year = 2026) {
  
  month_names <- c("January", "February", "March", "April", "May", "June",
                   "July", "August", "September", "October", "November", "December")
  
  switch(rpt_type,
         "monthly"   = paste0(rpt_year, "-", sprintf("%02d", rpt_period), "_", month_names[rpt_period]),
         "quarterly" = paste0(rpt_year, "-Q", rpt_period),
         "semi"      = paste0(rpt_year, "-H", rpt_period),
         "annual"    = as.character(rpt_year)
  )
}

get_report_title <- function(rpt_type, rpt_period, rpt_year = 2026) {
  
  label <- get_period_label(rpt_type, rpt_period, rpt_year)
  
  switch(rpt_type,
         "monthly"   = paste0("S.T.A.R. Program Monthly Report: ", label, " ", rpt_year),
         "quarterly" = paste0("S.T.A.R. Program Quarterly Report: ", label, " ", rpt_year),
         "semi"      = paste0("S.T.A.R. Program Semi-Annual Report: ", label, " ", rpt_year),
         "annual"    = paste0("S.T.A.R. Program Annual Report: ", rpt_year)
  )
}

# ============================================================================
# DATE RANGE FUNCTIONS (useful for report text)
# ============================================================================

get_period_start <- function(rpt_type, rpt_period, rpt_year = 2026) {
  
  switch(rpt_type,
         "monthly"   = as.Date(paste(rpt_year, rpt_period, 1, sep = "-")),
         "quarterly" = as.Date(paste(rpt_year, (rpt_period - 1) * 3 + 1, 1, sep = "-")),
         "semi"      = as.Date(paste(rpt_year, ifelse(rpt_period == 1, 1, 7), 1, sep = "-")),
         "annual"    = as.Date(paste(rpt_year, 1, 1, sep = "-"))
  )
}

get_period_end <- function(rpt_type, rpt_period, rpt_year = 2026) {
  
  switch(rpt_type,
         "monthly"   = ceiling_date(as.Date(paste(rpt_year, rpt_period, 1, sep = "-")), "month") - 1,
         "quarterly" = ceiling_date(as.Date(paste(rpt_year, rpt_period * 3, 1, sep = "-")), "month") - 1,
         "semi"      = as.Date(paste(rpt_year, ifelse(rpt_period == 1, 6, 12), 
                                     ifelse(rpt_period == 1, 30, 31), sep = "-")),
         "annual"    = as.Date(paste(rpt_year, 12, 31, sep = "-"))
  )
}

get_period_range_text <- function(rpt_type, rpt_period, rpt_year = 2026) {
  
  start_date <- get_period_start(rpt_type, rpt_period, rpt_year)
  end_date <- get_period_end(rpt_type, rpt_period, rpt_year)
  
  paste(format(start_date, "%B %d, %Y"), "to", format(end_date, "%B %d, %Y"))
}

# ============================================================================
# COMPARISON PERIOD FUNCTION (for prior period analysis)
# ============================================================================

get_prior_period <- function(rpt_type, rpt_period, rpt_year = 2026) {
  
  if (rpt_type == "monthly") {
    if (rpt_period == 1) {
      return(list(rpt_period = 12, rpt_year = rpt_year - 1))
    } else {
      return(list(rpt_period = rpt_period - 1, rpt_year = rpt_year))
    }
    
  } else if (rpt_type == "quarterly") {
    if (rpt_period == 1) {
      return(list(rpt_period = 4, rpt_year = rpt_year - 1))
    } else {
      return(list(rpt_period = rpt_period - 1, rpt_year = rpt_year))
    }
    
  } else if (rpt_type == "semi") {
    if (rpt_period == 1) {
      return(list(rpt_period = 2, rpt_year = rpt_year - 1))
    } else {
      return(list(rpt_period = 1, rpt_year = rpt_year))
    }
    
  } else if (rpt_type == "annual") {
    return(list(rpt_period = NULL, rpt_year = rpt_year - 1))
  }
}

# ============================================================================
# VALIDATION FUNCTION
# ============================================================================

validate_period_params <- function(rpt_type, rpt_period, rpt_year) {
  
  errors <- c()
  
  if (!rpt_type %in% c("monthly", "quarterly", "semi", "annual")) {
    errors <- c(errors, "Invalid rpt_type")
  }
  
  if (rpt_type == "monthly" && !rpt_period %in% 1:12) {
    errors <- c(errors, "Monthly rpt_period must be 1-12")
  }
  
  if (rpt_type == "quarterly" && !rpt_period %in% 1:4) {
    errors <- c(errors, "Quarterly rpt_period must be 1-4")
  }
  
  if (rpt_type == "semi" && !rpt_period %in% 1:2) {
    errors <- c(errors, "Semi-annual rpt_period must be 1 or 2")
  }
  
  if (!is.numeric(rpt_year) || rpt_year < 2026) {
    errors <- c(errors, "rpt_year must be 2026 or later (program start)")
  }
  
  if (length(errors) > 0) {
    stop(paste(errors, collapse = "; "))
  }
  
  return(TRUE)
}