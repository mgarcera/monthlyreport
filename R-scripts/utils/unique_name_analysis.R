# -----------------------------------------------------------------------------
# LOAD DEPENDENCIES
# -----------------------------------------------------------------------------

library(data.table)
library(purrr)
library(readxl)
library(here)
library(arrow)

library(dplyr)
library(stringr)

source(here("R-scripts", "utils", "mainconfig.R"))
source(here("R-scripts", "utils", "SR_FQ_Reshape.R"))

# -----------------------------------------------------------------------------
# HELPERS (vectorized; avoid rowwise/unnest where possible)
# -----------------------------------------------------------------------------

# Light heuristic: does a token look like a name?
is_probably_name <- function(x) {
  x <- str_squish(str_trim(x))
  x[x == ""] <- NA_character_

  allowed     <- str_detect(x, "^[A-Za-z][A-Za-z\\-\\' ]*$")
  no_digits   <- !str_detect(x, "\\d")
  no_email    <- !str_detect(x, "@")
  long_enough <- str_length(x) >= 2

  allowed & no_digits & no_email & long_enough & !is.na(x)
}

# Split by comma/pipe, then (optionally) split by spaces when both sides match counts.
# Returns a data.table with columns: wo_number, first_name, last_name
expand_names_dt <- function(dt) {
  # Normalize separators
  dt[, first_name := str_replace_all(first_name, "\\|", ",")]
  dt[, last_name  := str_replace_all(last_name,  "\\|", ",")]

  # Ensure character
  dt[, first_name := as.character(first_name)]
  dt[, last_name  := as.character(last_name)]

  # Split on comma into lists (fast, base strsplit)
  f_list <- strsplit(ifelse(is.na(dt$first_name), "", dt$first_name), "\\s*,\\s*")
  l_list <- strsplit(ifelse(is.na(dt$last_name),  "", dt$last_name),  "\\s*,\\s*")

  # Drop empty tokens
  f_list <- lapply(f_list, function(x) x[nzchar(x)])
  l_list <- lapply(l_list, function(x) x[nzchar(x)])

  # Pad to pair by position within row (same behavior as your rowwise padding)
  nf <- lengths(f_list); nl <- lengths(l_list)
  n  <- pmax(nf, nl, 1L)

  f_list <- Map(function(x, nn) { if (length(x) < nn) c(x, rep(NA_character_, nn - length(x))) else x }, f_list, n)
  l_list <- Map(function(x, nn) { if (length(x) < nn) c(x, rep(NA_character_, nn - length(x))) else x }, l_list, n)

  # Expand to long using data.table (very fast)
  out <- data.table(
    wo_number  = rep(dt$wo_number, n),
    first_name = unlist(f_list, use.names = FALSE),
    last_name  = unlist(l_list, use.names = FALSE)
  )

  out[, first_name := str_squish(str_trim(first_name))]
  out[, last_name  := str_squish(str_trim(last_name))]

  # Drop fully blank rows
  out <- out[!( (is.na(first_name) | first_name == "") & (is.na(last_name) | last_name == "") )]

  # ---- Space-split multi names ONLY when both sides have matching token counts (>1) and no hyphens ----
  # Compute token counts (vectorized)
  f_has_hyphen <- str_detect(out$first_name %||% "", "-")
  l_has_hyphen <- str_detect(out$last_name  %||% "", "-")

  # Count space tokens (treat NA/"" as 0/1 appropriately)
  f_tokens <- ifelse(is.na(out$first_name) | out$first_name == "", 0L,
                     1L + str_count(out$first_name, "\\s+"))
  l_tokens <- ifelse(is.na(out$last_name) | out$last_name == "", 0L,
                     1L + str_count(out$last_name, "\\s+"))

  split_needed <- (f_tokens > 1L) & (f_tokens == l_tokens) & !f_has_hyphen & !l_has_hyphen

  if (any(split_needed)) {
    to_split <- out[split_needed]
    keep     <- out[!split_needed]

    f2 <- strsplit(to_split$first_name, "\\s+")
    l2 <- strsplit(to_split$last_name,  "\\s+")

    nn <- lengths(f2) # same as lengths(l2)

    split_out <- data.table(
      wo_number  = rep(to_split$wo_number, nn),
      first_name = unlist(f2, use.names = FALSE),
      last_name  = unlist(l2, use.names = FALSE)
    )

    split_out[, first_name := str_squish(str_trim(first_name))]
    split_out[, last_name  := str_squish(str_trim(last_name))]

    out <- rbindlist(list(keep, split_out), use.names = TRUE, fill = TRUE)
  }

  out[]
}

# -----------------------------------------------------------------------------
# BUILD CLEAN, EXPANDED NAME ROWS (fast path)
# -----------------------------------------------------------------------------

base_dt <- reshape_flex_data(RAW_CSV_PATH, COL_MAP_PATH) %>%
  select(wo_number, wo_tc, contains("name")) %>%
  mutate(
    first_name = case_when(
      !(is.na(client_firstname) | client_firstname == "") ~ client_firstname,
      TRUE ~ senior_firstname
    ),
    last_name = case_when(
      !(is.na(client_lastname) | client_lastname == "") ~ client_lastname,
      TRUE ~ senior_lastname
    )
  ) %>%
  select(wo_number, first_name, last_name) %>%
  as.data.table()

unique_names_dt <- expand_names_dt(base_dt)

# Filter out obvious non-name tokens (vectorized)
unique_names_dt <- unique_names_dt[
  (is.na(first_name) | is_probably_name(first_name)) &
    (is.na(last_name)  | is_probably_name(last_name))
]

# Add full name
unique_names_dt[, name := fifelse(!is.na(first_name) & !is.na(last_name),
                                  str_squish(paste(first_name, last_name)),
                                  fifelse(!is.na(first_name), first_name,
                                          fifelse(!is.na(last_name), last_name, NA_character_)))]

# If you want it as a tibble/data.frame:
unique_names <- as_tibble(unique_names_dt)

# -----------------------------------------------------------------------------
# UNIQUE NAMES + LIST OF WO NUMBERS (fast data.table grouping)
# -----------------------------------------------------------------------------

unique_name_wo_dt <- unique_names_dt[
  , .(
    wo_numbers = list(unique(wo_number)),
    n_wo       = uniqueN(wo_number)
  ),
  by = .(first_name, last_name)
]

unique_name_wo <- as_tibble(unique_name_wo_dt)
