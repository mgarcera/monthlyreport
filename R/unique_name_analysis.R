# =============================================================================
# clean_client_names.R
#
# PURPOSE
# -------
# Input :
#   A CSV where each row is one survey question for a wo_number.
#   Column "fq" indicates whether the question asks for a first or last name.
#   Column "fa" holds the free-text answer (may contain junk, multiple names,
#   delimiters, digits, etc.).
#
# Pipeline:
#   1. Build name whitelists (SSA first names + Census surnames)
#   2. Read & normalise columns
#   3. Tag each row as first_name or last_name
#   4. Remove obvious non-name answers (junk words, digits-only, emails, etc.)
#   5. Split multi-name answers into separate tokens
#   6. Lowercase all tokens
#   7. Validate tokens against known-name whitelists
#   8. Export a review log of every dropped token
#   9. Pair the Nth first_name with the Nth last_name within each wo_number
#  10. Build a unique-name lookup with associated wo_numbers
#  11. Estimate unique clients served (with adjustment for dropped last names)
#
# =============================================================================

# -- Dependencies -------------------------------------------------------------
library(data.table)
library(stringr)
library(here)

source(here("R", "config.R"))
source(here("R", "SR_FQ_Reshape.R"))

raw_csv_path <- here("data", "inputs", "client_names_Y2025.csv")


# =============================================================================
# 1. BUILD NAME WHITELISTS  (one-time setup, cached to disk)
# =============================================================================

cache_dir <- here("data", "cache")
if (!dir.exists(cache_dir)) dir.create(cache_dir, recursive = TRUE)

# ---- First names (SSA) ------------------------------------------------------
first_name_cache <- file.path(cache_dir, "ssa_first_names.rds")

if (file.exists(first_name_cache)) {
  ssa_first_names <- readRDS(first_name_cache)
} else {
  if (!requireNamespace("babynames", quietly = TRUE)) {
    install.packages("babynames")
  }
  ssa_first_names <- unique(tolower(babynames::babynames$name))
  saveRDS(ssa_first_names, first_name_cache)
  message(sprintf("Cached %s SSA first names.",
                  format(length(ssa_first_names), big.mark = ",")))
}

# ---- Last names (US Census) -------------------------------------------------
last_name_cache <- file.path(cache_dir, "census_last_names.rds")

if (file.exists(last_name_cache)) {
  census_last_names <- readRDS(last_name_cache)
} else {
  census_url <- "https://www2.census.gov/topics/genealogy/2010surnames/names.zip"
  tmp_zip    <- tempfile(fileext = ".zip")
  tmp_dir    <- tempdir()

  download.file(census_url, tmp_zip, mode = "wb")
  unzip(tmp_zip, exdir = tmp_dir)

  census_file <- list.files(tmp_dir, pattern = "Names_2010Census\\.csv$",
                            full.names = TRUE, ignore.case = TRUE)
  if (length(census_file) == 0) {
    census_file <- list.files(tmp_dir, pattern = "\\.csv$",
                              full.names = TRUE)[1]
  }

  census_raw        <- fread(census_file, select = 1)
  census_last_names <- unique(tolower(census_raw[[1]]))
  census_last_names <- census_last_names[nzchar(census_last_names)]

  saveRDS(census_last_names, last_name_cache)
  unlink(tmp_zip)
  message(sprintf("Cached %s Census last names.",
                  format(length(census_last_names), big.mark = ",")))
}

# ---- Combined lookup set ----------------------------------------------------
all_known_names <- unique(c(ssa_first_names, census_last_names))
message(sprintf("Name whitelist loaded: %s entries.",
                format(length(all_known_names), big.mark = ",")))


# =============================================================================
# 2. HELPER FUNCTIONS
# =============================================================================

junk_words <- c(
  "n/a", "na", "none", "unknown", "refused", "test", "the", "this",
  "client", "mother", "of", "do not know", "i don't know", "i don?t know",
  "has", "know", "not", "yes", "no", "violence"
)

#' Structural check: does the token have name-like characters?
passes_structure_check <- function(x) {
  x <- str_squish(str_trim(x))
  x[x == ""] <- NA_character_

  ok_chars    <- str_detect(x, "^[a-z][a-z\\-\\' ]*$")
  no_digits   <- !str_detect(x, "\\d")
  no_email    <- !str_detect(x, "@")
  long_enough <- nchar(x) >= 2
  not_junk    <- !(x %in% junk_words)

  ok_chars & no_digits & no_email & long_enough & not_junk & !is.na(x)
}

#' Full validation: structure check + whitelist match
is_valid_name <- function(x) {
  passes_structure_check(x) & (x %in% all_known_names)
}


# =============================================================================
# 3. READ & INITIAL CLEAN
# =============================================================================

raw <- fread(raw_csv_path, colClasses = "character")

setnames(raw, names(raw)[1:5],
         c("wo_number", "wo_tc", "created", "fq", "fa"))

# ── Capture original wo_number count before any filtering ──
total_wo_numbers_original <- uniqueN(raw$wo_number)

raw[, name_field := fifelse(
  str_detect(tolower(fq), "first"), "first_name", "last_name"
)]


# =============================================================================
# 4. PRE-FILTER: REMOVE OBVIOUS NON-NAME ANSWERS
# =============================================================================

raw[, fa_clean := str_remove_all(fa, "[[:digit:]]")]
raw[, fa_clean := str_squish(str_trim(fa_clean))]

raw <- raw[!is.na(fa_clean) & fa_clean != ""]

raw[, fa_lower := tolower(str_remove_all(fa_clean, "[[:punct:]]"))]
raw <- raw[!(fa_lower %in% junk_words)]
raw[, fa_lower := NULL]

raw <- raw[!str_detect(tolower(fa_clean), "members|homeless")]
raw <- raw[str_count(fa_clean, "[,|]") <= 3]


# =============================================================================
# 5. SPLIT MULTI-NAME ANSWERS INTO INDIVIDUAL TOKENS
# =============================================================================

raw[, fa_clean := str_replace_all(fa_clean, "\\|", ",")]
raw[, tokens := strsplit(fa_clean, "\\s*,\\s*")]

long <- raw[, .(
  token = unlist(tokens)
), by = .(wo_number, wo_tc, created, name_field, fa)]

long[, has_hyphen := str_detect(token, "-")]
long[, n_words   := 1L + str_count(token, "\\s+")]

needs_split <- long[has_hyphen == FALSE & n_words > 1]
no_split    <- long[!(has_hyphen == FALSE & n_words > 1)]

if (nrow(needs_split) > 0) {
  split_rows <- needs_split[, .(
    token = unlist(strsplit(token, "\\s+"))
  ), by = .(wo_number, wo_tc, created, name_field, fa)]

  long <- rbindlist(list(
    no_split[, .(wo_number, wo_tc, created, name_field, fa, token)],
    split_rows
  ), use.names = TRUE)
} else {
  long <- long[, .(wo_number, wo_tc, created, name_field, fa, token)]
}

long[, token := str_squish(str_trim(token))]
long <- long[token != "" & !is.na(token)]


# =============================================================================
# 6. LOWERCASE ALL TOKENS
# =============================================================================

long[, token := tolower(token)]


# =============================================================================
# 7. VALIDATE TOKENS AGAINST NAME WHITELIST
# =============================================================================

long[, is_valid := is_valid_name(token)]


# =============================================================================
# 8. EXPORT DROPPED-TOKEN LOG FOR REVIEW
# =============================================================================

dropped <- long[is_valid == FALSE]

# ── Counts needed for estimation later ──
n_dropped_last_name_tokens  <- nrow(dropped[name_field == "last_name"])
n_dropped_first_name_tokens <- nrow(dropped[name_field == "first_name"])

# Unique dropped last-name tokens (for the distinct-name estimate)
dropped_last_unique <- uniqueN(dropped[name_field == "last_name"]$token)

if (nrow(dropped) > 0) {
  dropped_log <- dropped[, .(wo_number, name_field,
                             original_answer = fa, dropped_token = token)]

  dropped_summary <- dropped[, .(
    times_dropped = .N,
    field         = paste(sort(unique(name_field)), collapse = " / "),
    example_wo    = wo_number[1]
  ), by = .(dropped_token = token)][order(-times_dropped)]

  log_dir <- here("data", "outputs")
  if (!dir.exists(log_dir)) dir.create(log_dir, recursive = TRUE)

  fwrite(dropped_log,
         file.path(log_dir, "dropped_tokens_detail.csv"))
  fwrite(dropped_summary,
         file.path(log_dir, "dropped_tokens_summary.csv"))

  message(sprintf(
    "── Dropped %s token occurrences (%s unique). Logs written to data/outputs/ ──",
    format(nrow(dropped_log), big.mark = ","),
    format(nrow(dropped_summary), big.mark = ",")
  ))
  message("Top 20 dropped tokens:")
  print(head(dropped_summary, 20))
}

# Keep only validated names
long <- long[is_valid == TRUE]
long[, c("is_valid", "fa") := NULL]


# =============================================================================
# 9. PAIR FIRST + LAST NAMES BY POSITION WITHIN EACH WO_NUMBER
# =============================================================================

long[, response_order := seq_len(.N), by = .(wo_number, name_field)]

wide <- dcast(
  long,
  wo_number + wo_tc + created + response_order ~ name_field,
  value.var = "token",
  fill = NA_character_
)

if (!"first_name" %in% names(wide)) wide[, first_name := NA_character_]
if (!"last_name"  %in% names(wide)) wide[, last_name  := NA_character_]

wide <- wide[!(is.na(first_name) & is.na(last_name))]


# =============================================================================
# 10. BUILD FULL NAME & FINAL OUTPUT
# =============================================================================

wide[, name := fcase(
  !is.na(first_name) & !is.na(last_name), paste(first_name, last_name),
  !is.na(first_name),                      first_name,
  !is.na(last_name),                       last_name,
  default = NA_character_
)]

clean_names <- wide[, .(wo_number, wo_tc, created, response_order,
                        first_name, last_name, name)]
setkey(clean_names, wo_number, response_order)


# =============================================================================
# 11. UNIQUE NAME → WO_NUMBER LOOKUP
# =============================================================================

unique_name_wo <- clean_names[
  , .(
    wo_numbers = list(unique(wo_number)),
    n_wo       = uniqueN(wo_number)
  ),
  by = .(first_name, last_name, name)
]
setorder(unique_name_wo, -n_wo)


# =============================================================================
# 12. ESTIMATE UNIQUE CLIENTS SERVED
# =============================================================================
#
# The whitelist catches ~100% of real first names but misses some legitimate
# last names (unusual spellings, non-Western surnames, etc.).
# Conservative estimate: ~75% of dropped last_name tokens are real names.
#
# Approach:
#   confirmed unique names   = nrow(unique_name_wo)
#   missed last-name tokens  = dropped_last_unique × 0.75
#   estimated unique clients = confirmed + missed
#
# This is an UPPER BOUND adjustment — some of those missed last names may
# belong to people already counted (same first name, different last name
# spelling).  The true number is between confirmed and estimated.
# =============================================================================

n_confirmed_unique   <- nrow(unique_name_wo)
n_missed_last_names  <- round(dropped_last_unique * 0.75)
n_estimated_clients  <- n_confirmed_unique + n_missed_last_names

# Also count wo_numbers that survived into clean_names
n_wo_in_clean <- uniqueN(clean_names$wo_number)

message("\n")
message("═══════════════════════════════════════════════════════════════")
message("  UNIQUE CLIENT ESTIMATE")
message("═══════════════════════════════════════════════════════════════")
message(sprintf("  Original wo_numbers in file       : %s",
                format(total_wo_numbers_original, big.mark = ",")))
message(sprintf("  wo_numbers with ≥1 valid name     : %s",
                format(n_wo_in_clean, big.mark = ",")))
message(sprintf("  Confirmed unique (first, last)    : %s",
                format(n_confirmed_unique, big.mark = ",")))
message("")
message(sprintf("  Dropped last-name tokens (unique) : %s",
                format(dropped_last_unique, big.mark = ",")))
message(sprintf("  Est. real names among those (75%%) : %s",
                format(n_missed_last_names, big.mark = ",")))
message("")
message(sprintf("  ► Estimated unique clients served : %s",
                format(n_estimated_clients, big.mark = ",")))
message(sprintf("    (range: %s – %s)",
                format(n_confirmed_unique, big.mark = ","),
                format(n_estimated_clients, big.mark = ",")))
message("═══════════════════════════════════════════════════════════════")


# =============================================================================
# clean_client_names.R
#
# PURPOSE
# -------
# Input :
#   A CSV where each row is one survey question for a wo_number.
#   Column "fq" indicates whether the question asks for a first or last name.
#   Column "fa" holds the free-text answer (may contain junk, multiple names,
#   delimiters, digits, etc.).
#
# Pipeline:
#   1. Build name whitelists (SSA first names + Census surnames)
#   2. Read & normalise columns
#   3. Tag each row as first_name or last_name
#   4. Remove obvious non-name answers (junk words, digits-only, emails, etc.)
#   5. Split multi-name answers into separate tokens
#   6. Lowercase all tokens
#   7. Validate tokens against known-name whitelists
#   8. Export a review log of every dropped token
#   9. Pair the Nth first_name with the Nth last_name within each wo_number
#  10. Build a unique-name lookup with associated wo_numbers
#  11. Estimate unique clients served (with adjustment for dropped last names)
#  12. Map 2026 created dates to weeks & join with weekly_demand
#
# =============================================================================

# -- Dependencies -------------------------------------------------------------
library(data.table)
library(stringr)
library(lubridate)
library(here)

source(here("R", "config.R"))
source(here("R", "SR_FQ_Reshape.R"))

raw_csv_path <- here("data", "inputs", "client_names_Y2025.csv")


# =============================================================================
# 1. BUILD NAME WHITELISTS  (one-time setup, cached to disk)
# =============================================================================

cache_dir <- here("data", "cache")
if (!dir.exists(cache_dir)) dir.create(cache_dir, recursive = TRUE)

# ---- First names (SSA) ------------------------------------------------------
first_name_cache <- file.path(cache_dir, "ssa_first_names.rds")

if (file.exists(first_name_cache)) {
  ssa_first_names <- readRDS(first_name_cache)
} else {
  if (!requireNamespace("babynames", quietly = TRUE)) {
    install.packages("babynames")
  }
  ssa_first_names <- unique(tolower(babynames::babynames$name))
  saveRDS(ssa_first_names, first_name_cache)
  message(sprintf("Cached %s SSA first names.",
                  format(length(ssa_first_names), big.mark = ",")))
}

# ---- Last names (US Census) -------------------------------------------------
last_name_cache <- file.path(cache_dir, "census_last_names.rds")

if (file.exists(last_name_cache)) {
  census_last_names <- readRDS(last_name_cache)
} else {
  census_url <- "https://www2.census.gov/topics/genealogy/2010surnames/names.zip"
  tmp_zip    <- tempfile(fileext = ".zip")
  tmp_dir    <- tempdir()

  download.file(census_url, tmp_zip, mode = "wb")
  unzip(tmp_zip, exdir = tmp_dir)

  census_file <- list.files(tmp_dir, pattern = "Names_2010Census\\.csv$",
                            full.names = TRUE, ignore.case = TRUE)
  if (length(census_file) == 0) {
    census_file <- list.files(tmp_dir, pattern = "\\.csv$",
                              full.names = TRUE)[1]
  }

  census_raw        <- fread(census_file, select = 1)
  census_last_names <- unique(tolower(census_raw[[1]]))
  census_last_names <- census_last_names[nzchar(census_last_names)]

  saveRDS(census_last_names, last_name_cache)
  unlink(tmp_zip)
  message(sprintf("Cached %s Census last names.",
                  format(length(census_last_names), big.mark = ",")))
}

# ---- Combined lookup set ----------------------------------------------------
all_known_names <- unique(c(ssa_first_names, census_last_names))
message(sprintf("Name whitelist loaded: %s entries.",
                format(length(all_known_names), big.mark = ",")))


# =============================================================================
# 2. HELPER FUNCTIONS
# =============================================================================

junk_words <- c(
  "n/a", "na", "none", "unknown", "refused", "test", "the", "this",
  "client", "mother", "of", "do not know", "i don't know", "i don?t know",
  "has", "know", "not", "yes", "no", "violence"
)

passes_structure_check <- function(x) {
  x <- str_squish(str_trim(x))
  x[x == ""] <- NA_character_

  ok_chars    <- str_detect(x, "^[a-z][a-z\\-\\' ]*$")
  no_digits   <- !str_detect(x, "\\d")
  no_email    <- !str_detect(x, "@")
  long_enough <- nchar(x) >= 2
  not_junk    <- !(x %in% junk_words)

  ok_chars & no_digits & no_email & long_enough & not_junk & !is.na(x)
}

is_valid_name <- function(x) {
  passes_structure_check(x) & (x %in% all_known_names)
}


# =============================================================================
# 3. READ & INITIAL CLEAN
# =============================================================================

raw <- fread(raw_csv_path, colClasses = "character")

setnames(raw, names(raw)[1:5],
         c("wo_number", "wo_tc", "created", "fq", "fa"))

total_wo_numbers_original <- uniqueN(raw$wo_number)

raw[, name_field := fifelse(
  str_detect(tolower(fq), "first"), "first_name", "last_name"
)]


# =============================================================================
# 4. PRE-FILTER: REMOVE OBVIOUS NON-NAME ANSWERS
# =============================================================================

raw[, fa_clean := str_remove_all(fa, "[[:digit:]]")]
raw[, fa_clean := str_squish(str_trim(fa_clean))]

raw <- raw[!is.na(fa_clean) & fa_clean != ""]

raw[, fa_lower := tolower(str_remove_all(fa_clean, "[[:punct:]]"))]
raw <- raw[!(fa_lower %in% junk_words)]
raw[, fa_lower := NULL]

raw <- raw[!str_detect(tolower(fa_clean), "members|homeless")]
raw <- raw[str_count(fa_clean, "[,|]") <= 3]


# =============================================================================
# 5. SPLIT MULTI-NAME ANSWERS INTO INDIVIDUAL TOKENS
# =============================================================================

raw[, fa_clean := str_replace_all(fa_clean, "\\|", ",")]
raw[, tokens := strsplit(fa_clean, "\\s*,\\s*")]

long <- raw[, .(
  token = unlist(tokens)
), by = .(wo_number, wo_tc, created, name_field, fa)]

long[, has_hyphen := str_detect(token, "-")]
long[, n_words   := 1L + str_count(token, "\\s+")]

needs_split <- long[has_hyphen == FALSE & n_words > 1]
no_split    <- long[!(has_hyphen == FALSE & n_words > 1)]

if (nrow(needs_split) > 0) {
  split_rows <- needs_split[, .(
    token = unlist(strsplit(token, "\\s+"))
  ), by = .(wo_number, wo_tc, created, name_field, fa)]

  long <- rbindlist(list(
    no_split[, .(wo_number, wo_tc, created, name_field, fa, token)],
    split_rows
  ), use.names = TRUE)
} else {
  long <- long[, .(wo_number, wo_tc, created, name_field, fa, token)]
}

long[, token := str_squish(str_trim(token))]
long <- long[token != "" & !is.na(token)]


# =============================================================================
# 6. LOWERCASE ALL TOKENS
# =============================================================================

long[, token := tolower(token)]


# =============================================================================
# 7. VALIDATE TOKENS AGAINST NAME WHITELIST
# =============================================================================

long[, is_valid := is_valid_name(token)]


# =============================================================================
# 8. EXPORT DROPPED-TOKEN LOG FOR REVIEW
# =============================================================================

dropped <- long[is_valid == FALSE]

n_dropped_last_name_tokens  <- nrow(dropped[name_field == "last_name"])
n_dropped_first_name_tokens <- nrow(dropped[name_field == "first_name"])
dropped_last_unique <- uniqueN(dropped[name_field == "last_name"]$token)

if (nrow(dropped) > 0) {
  dropped_log <- dropped[, .(wo_number, name_field,
                             original_answer = fa, dropped_token = token)]

  dropped_summary <- dropped[, .(
    times_dropped = .N,
    field         = paste(sort(unique(name_field)), collapse = " / "),
    example_wo    = wo_number[1]
  ), by = .(dropped_token = token)][order(-times_dropped)]

  log_dir <- here("data", "outputs")
  if (!dir.exists(log_dir)) dir.create(log_dir, recursive = TRUE)

  fwrite(dropped_log,
         file.path(log_dir, "dropped_tokens_detail.csv"))
  fwrite(dropped_summary,
         file.path(log_dir, "dropped_tokens_summary.csv"))

  message(sprintf(
    "── Dropped %s token occurrences (%s unique). Logs written to data/outputs/ ──",
    format(nrow(dropped_log), big.mark = ","),
    format(nrow(dropped_summary), big.mark = ",")
  ))
  message("Top 20 dropped tokens:")
  print(head(dropped_summary, 20))
}

long <- long[is_valid == TRUE]
long[, c("is_valid", "fa") := NULL]


# =============================================================================
# 9. PAIR FIRST + LAST NAMES BY POSITION WITHIN EACH WO_NUMBER
# =============================================================================

long[, response_order := seq_len(.N), by = .(wo_number, name_field)]

wide <- dcast(
  long,
  wo_number + wo_tc + created + response_order ~ name_field,
  value.var = "token",
  fill = NA_character_
)

if (!"first_name" %in% names(wide)) wide[, first_name := NA_character_]
if (!"last_name"  %in% names(wide)) wide[, last_name  := NA_character_]

wide <- wide[!(is.na(first_name) & is.na(last_name))]


# =============================================================================
# 10. BUILD FULL NAME & FINAL OUTPUT
# =============================================================================

wide[, name := fcase(
  !is.na(first_name) & !is.na(last_name), paste(first_name, last_name),
  !is.na(first_name),                      first_name,
  !is.na(last_name),                       last_name,
  default = NA_character_
)]

clean_names <- wide[, .(wo_number, wo_tc, created, response_order,
                        first_name, last_name, name)]
setkey(clean_names, wo_number, response_order)


# =============================================================================
# 11. UNIQUE NAME → WO_NUMBER LOOKUP
# =============================================================================

unique_name_wo <- clean_names[
  , .(
    wo_numbers = list(unique(wo_number)),
    n_wo       = uniqueN(wo_number)
  ),
  by = .(first_name, last_name, name)
]
setorder(unique_name_wo, -n_wo)


# =============================================================================
# 12. ESTIMATE UNIQUE CLIENTS SERVED
# =============================================================================

n_confirmed_unique   <- nrow(unique_name_wo)
n_missed_last_names  <- round(dropped_last_unique * 0.75)
n_estimated_clients  <- n_confirmed_unique + n_missed_last_names

n_wo_in_clean <- uniqueN(clean_names$wo_number)

message("\n")
message("═══════════════════════════════════════════════════════════════")
message("  UNIQUE CLIENT ESTIMATE")
message("═══════════════════════════════════════════════════════════════")
message(sprintf("  Original wo_numbers in file       : %s",
                format(total_wo_numbers_original, big.mark = ",")))
message(sprintf("  wo_numbers with ≥1 valid name     : %s",
                format(n_wo_in_clean, big.mark = ",")))
message(sprintf("  Confirmed unique (first, last)    : %s",
                format(n_confirmed_unique, big.mark = ",")))
message("")
message(sprintf("  Dropped last-name tokens (unique) : %s",
                format(dropped_last_unique, big.mark = ",")))
message(sprintf("  Est. real names among those (75%%) : %s",
                format(n_missed_last_names, big.mark = ",")))
message("")
message(sprintf("  ► Estimated unique clients served : %s",
                format(n_estimated_clients, big.mark = ",")))
message(sprintf("    (range: %s – %s)",
                format(n_confirmed_unique, big.mark = ","),
                format(n_estimated_clients, big.mark = ",")))
message("═══════════════════════════════════════════════════════════════")

# =============================================================================
# 13. MAP 2026 CREATED DATES TO WEEKS & JOIN WITH WEEKLY DEMAND
# =============================================================================
#
# weekly_demand has:
#   Week      – the Monday that starts each week (first = 2024-12-30)
#   demand_25 – total wo_numbers for that week
#
# clean_names has:
#   created   – mm/dd/yyyy date strings (starting 1/1/2026)
#
# We need to:
#   a) Parse the created dates
#   b) Floor each date to the Monday that starts its week
#   c) Count distinct wo_numbers per week → demand_26
#   d) Join onto weekly_demand by Week
# =============================================================================

# ---- a) Parse created dates from clean_names --------------------------------
# The created column is mm/dd/yyyy (e.g. "1/6/2026")
clean_names[, created_date := mdy(created)]

# ---- b) Floor to the Monday that starts the week ----------------------------
# weekly_demand weeks start on Monday (2024-12-30 is a Monday).
# floor_date with week_start = 1 (Monday) gives us the matching key.
clean_names[, Week := floor_date(created_date, unit = "week", week_start = 1)]

# ---- c) Count distinct wo_numbers per week → demand_26 ----------------------

weekly_demand <- read.csv(here("data","inputs","weekly_unique_work_orders 1.csv"))%>%
  rename(demand_25 = 3)%>%
  mutate(
    week_start = as.Date(week), # Convert string to Date

    # Standard Week: Starts counting from Jan 1st (days 1-7 are week 1)
    std_week = week(week_start),

    # ISO Week: Standardized international week (starts on Monday)
    iso_week = isoweek(week_start)
  )%>%
  select(iso_week,demand_25)

demand_Y2026 <- reshape_flex_data(RAW_CSV_PATH,COL_MAP_PATH)%>%
  mutate(iso_week = isoweek(as.Date(created_date, format = "%m/%d/%Y")))%>%
  group_by(iso_week)%>%
  summarise(demand_26 = n())%>%
  select(iso_week,demand_26)



# Left join: keep all weeks from weekly_demand, add demand_26 where available
weekly_demand <- merge(
  weekly_demand,
  demand_Y2026,
  by = "iso_week",
  all.x = TRUE
)%>%
  mutate(perc_change = (demand_25/demand_26))

filter_weekly <- weekly_demand %>%
  filter(iso_week <= 7)

mean_change <- sum(filter_weekly$demand_25)/sum(filter_weekly$demand_26)

perc_unique <- n_estimated_clients/total_wo_numbers_original

est_demand <- sum(weekly_demand$demand_25)/mean_change

est_unique_clients <- perc_unique * est_demand
message("═══════════════════════════════════════════════════════════════")

message(sprintf("Estimated Unique Client Served 2026: %s",
                format(est_unique_clients, big.mark = ",")))







