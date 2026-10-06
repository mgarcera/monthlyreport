library(data.table)

BED_AVAILABILITY_GROUP_ORDER <- c(
  "Men",
  "Women",
  "Families",
  "Men/Women",
  "Youth",
  "DV",
  "Low Barrier"
)

BED_AVAILABILITY_SHELTER_TYPE_ORDER <- c(
  "Existing Shelter",
  "Seasonal Shelter",
  "Resource Center",
  "Alternate Shelter"
)

normalize_bed_population <- function(x) {
  mapped <- dplyr::recode(
    trimws(x),
    "Domestic Violence (DV)" = "DV",
    "Men or women" = "Men/Women",
    .default = trimws(x)
  )
  mapped
}

parse_bed_numeric <- function(x) {
  out <- ifelse(is.na(x), "", x)
  out <- gsub(",", "", out)
  out <- trimws(out)
  out[out == ""] <- NA_character_
  as.numeric(out)
}

clean_bed_note_text <- function(x) {
  out <- ifelse(is.na(x), "", x)
  out <- trimws(out)
  out[out == ""] <- NA_character_
  out
}

normalize_bed_hours_note <- function(x) {
  out <- ifelse(is.na(x), "", x)
  out <- gsub("[\r\n\t]+", " ", out)
  out <- gsub("\\s+", " ", out)
  out <- trimws(out)
  out[out == ""] <- NA_character_
  out
}

extract_bed_time_range <- function(note_text) {
  if (is.na(note_text) || !nzchar(note_text)) {
    return(list(open_time = NA_character_, close_time = NA_character_))
  }

  pattern <- "([0-9]{1,2}(?::[0-9]{2})?\\s*[AaPp][Mm])\\s*-\\s*([0-9]{1,2}(?::[0-9]{2})?\\s*[AaPp][Mm])"
  match <- regexec(pattern, note_text, perl = TRUE)
  pieces <- regmatches(note_text, match)[[1]]

  if (length(pieces) < 3) {
    return(list(open_time = NA_character_, close_time = NA_character_))
  }

  list(
    open_time = toupper(gsub("\\s+", "", pieces[2])),
    close_time = toupper(gsub("\\s+", "", pieces[3]))
  )
}

classify_bed_operating_pattern <- function(note_text) {
  note_lower <- tolower(note_text)

  has_overnight_only <- grepl("overnight\\s*only", note_lower)
  has_open_close <- grepl("open\\s*[0-9]", note_lower) ||
    grepl("[0-9]{1,2}(?::[0-9]{2})?\\s*[ap]m\\s*-\\s*[0-9]{1,2}(?::[0-9]{2})?\\s*[ap]m", note_lower, perl = TRUE)
  has_weekday_weekend <- grepl("weekdays", note_lower) && grepl("weekends", note_lower)
  has_24_7 <- grepl("24/7|24\\s*/\\s*7|24 hour|24hr", note_lower)

  operating_pattern <- if (has_weekday_weekend && has_24_7) {
    "weekday_weekend_split"
  } else if (has_overnight_only && has_open_close) {
    "overnight_only_window"
  } else if (has_open_close) {
    "open_close_window"
  } else if (has_overnight_only) {
    "overnight_only"
  } else {
    "unparsed_limited_hours"
  }

  weekend_pattern <- if (has_weekday_weekend && has_24_7) "24/7 on weekends" else NA_character_

  list(
    operating_pattern = operating_pattern,
    weekend_pattern = weekend_pattern
  )
}

derive_bed_operating_hours_display <- function(hours_note_raw, operating_pattern, open_time, close_time, weekend_pattern) {
  if (!is.na(open_time) && !is.na(close_time) && !is.na(weekend_pattern) && operating_pattern == "weekday_weekend_split") {
    return(paste0(open_time, " to ", close_time, " on weekdays; ", weekend_pattern))
  }

  if (!is.na(open_time) && !is.na(close_time)) {
    return(paste0(open_time, " to ", close_time))
  }

  if (!is.na(operating_pattern) && operating_pattern == "overnight_only") {
    return("Overnight only")
  }

  if (!is.na(hours_note_raw) && nzchar(hours_note_raw)) {
    return(hours_note_raw)
  }

  NA_character_
}

BED_FOLLOW_UP_NOTE_TAG_ORDER <- c(
  "Bed count unavailable",
  "Agency did not answer",
  "No answer",
  "Contact attempted",
  "Voicemail / phone issue",
  "Prior count unknown",
  "Opens later"
)

derive_bed_follow_up_tags <- function(note_text_lower) {
  if (is.na(note_text_lower) || !nzchar(note_text_lower)) {
    return(character(0))
  }

  tags <- character(0)

  if (grepl("bed count not available|not available till|not available until|delayed", note_text_lower)) {
    tags <- c(tags, "Bed count unavailable")
  }

  if (grepl("agency did not answer|shelter did not answer", note_text_lower)) {
    tags <- c(tags, "Agency did not answer")
  }

  if (grepl("(^|[^a-z])no answer([^a-z]|$)|no answers from shelter|no answer from shelter|called no answer", note_text_lower, perl = TRUE)) {
    tags <- c(tags, "No answer")
  }

  if (grepl("attempted to contact|attempted to call|attempted to make contact|attempt made by ash", note_text_lower)) {
    tags <- c(tags, "Contact attempted")
  }

  if (grepl("voicemail|vm left|no ring|phone not in service|phone out of service|unable to reach", note_text_lower)) {
    tags <- c(tags, "Voicemail / phone issue")
  }

  if (grepl("unaware of prior bed count|unaware of prior bed counts|unaware of bed count prior to shift|reporting last bed count per star dispatcher", note_text_lower)) {
    tags <- c(tags, "Prior count unknown")
  }

  if (grepl("opens tonight|opens at|shelter opens at", note_text_lower)) {
    tags <- c(tags, "Opens later")
  }

  tags <- unique(tags)
  tags[order(match(tags, BED_FOLLOW_UP_NOTE_TAG_ORDER))]
}

split_bed_note_tags <- function(tag_string) {
  if (is.na(tag_string) || !nzchar(tag_string)) {
    return(character(0))
  }

  tags <- trimws(unlist(strsplit(tag_string, "\\|\\|", perl = TRUE)))
  unique(tags[nzchar(tags)])
}

format_bed_follow_up_tags <- function(tags) {
  tags <- unique(stats::na.omit(tags))
  tags <- tags[nzchar(tags)]

  if (length(tags) == 0) {
    return(NA_character_)
  }

  ordered <- tags[order(match(tags, BED_FOLLOW_UP_NOTE_TAG_ORDER))]
  paste(ordered, collapse = " || ")
}

format_bed_follow_up_summary <- function(tag_string) {
  if (is.na(tag_string) || !nzchar(tag_string)) {
    return(NA_character_)
  }

  tags <- trimws(unlist(strsplit(tag_string, "\\|\\|", perl = TRUE)))
  tags <- tags[nzchar(tags)]

  if (length(tags) == 0) {
    return(NA_character_)
  }

  paste0("DFSS notes mention: ", paste(tags, collapse = "; "), ".")
}

infer_bed_site_exceptions <- function(filtered_dt) {
  if (is.null(filtered_dt) || nrow(filtered_dt) == 0) {
    return(data.table::data.table())
  }

  notes_by_site <- filtered_dt[, .(
    shelter_type = as.character(first(shelter_type)),
    site_note_text = paste(unique(stats::na.omit(site_notes)), collapse = " || "),
    note_blob = paste(
      unique(stats::na.omit(c(site_notes, shift_1_notes, shift_2_notes, shift_3_notes))),
      collapse = " || "
    )
  ), by = .(site_id, agency, site_name, population_group)]

  if (nrow(notes_by_site) == 0) {
    return(notes_by_site)
  }

  notes_by_site[, note_blob_lower := tolower(note_blob)]
  notes_by_site[, has_limited_hours_note := grepl("overnight\\s*only|open\\s*[0-9].*only", note_blob_lower)]
  notes_by_site[, has_delay_note := grepl("bed count not available|not available till|not available until|delayed", note_blob_lower)]
  notes_by_site[, has_no_answer_note := grepl("did not answer|no answer", note_blob_lower)]
  notes_by_site[, has_seasonal_context := shelter_type == "Seasonal Shelter" | grepl("available until", note_blob_lower)]
  notes_by_site[, has_decompression_note := grepl("decompress", note_blob_lower)]
  notes_by_site[, note_tags := vapply(note_blob_lower, function(x) {
    format_bed_follow_up_tags(derive_bed_follow_up_tags(x))
  }, character(1))]
  notes_by_site[
    grepl("^SGA$", agency, ignore.case = TRUE) &
      grepl("no\\s+ovn\\s+staff|no\\s+overnight\\s+staff|no\\s+staff\\s+overnight|unavailable\\s+on\\s+weekends|no\\s+weekend\\s+staff", note_blob_lower, perl = TRUE),
    note_tags := format_bed_follow_up_tags(c(split_bed_note_tags(note_tags), "No Overnight/Weekend Staffing"))
  ]
  notes_by_site[, has_follow_up_note := !is.na(note_tags) & nzchar(note_tags)]
  notes_by_site[, note_summary := vapply(note_tags, format_bed_follow_up_summary, character(1))]
  notes_by_site[, hours_note_raw := fifelse(
    !is.na(site_note_text) & nzchar(site_note_text),
    normalize_bed_hours_note(site_note_text),
    normalize_bed_hours_note(note_blob)
  )]

  parsed_hours <- lapply(notes_by_site$hours_note_raw, extract_bed_time_range)
  pattern_info <- lapply(notes_by_site$hours_note_raw, classify_bed_operating_pattern)
  notes_by_site[, open_time := vapply(parsed_hours, function(x) x$open_time, character(1))]
  notes_by_site[, close_time := vapply(parsed_hours, function(x) x$close_time, character(1))]
  notes_by_site[, operating_pattern := vapply(pattern_info, function(x) x$operating_pattern, character(1))]
  notes_by_site[, weekend_pattern := vapply(pattern_info, function(x) {
    if (is.null(x$weekend_pattern) || length(x$weekend_pattern) == 0) NA_character_ else x$weekend_pattern
  }, character(1))]
  notes_by_site[, operating_hours_display := mapply(
    derive_bed_operating_hours_display,
    hours_note_raw,
    operating_pattern,
    open_time,
    close_time,
    weekend_pattern,
    USE.NAMES = FALSE
  )]

  notes_by_site[, exception_type := fifelse(
    has_decompression_note,
    "Decompression",
    fifelse(
      has_limited_hours_note,
      "Limited-hours reporting",
      fifelse(
        has_follow_up_note,
        "Note-based review",
        fifelse(
          has_seasonal_context,
          "Seasonal context",
          NA_character_
        )
      )
    )
  )]

  notes_by_site[, affects := fifelse(
    has_decompression_note,
    "Open-bed interpretation; Occupied Beds*",
    fifelse(
      has_limited_hours_note,
      "Blank-count review",
      fifelse(
        has_follow_up_note,
        "Blank-count review",
        fifelse(
          has_seasonal_context,
          "Interpretation",
          "Blank-count review"
        )
      )
    )
  )]

  notes_by_site[, blank_latest_count_treatment := fifelse(
    has_limited_hours_note,
    "exclude_for_limited_hours_site",
    "requires_review"
  )]

  notes_by_site[, occupied_calc_valid := !has_decompression_note]
  notes_by_site[, special_condition_type := fifelse(has_decompression_note, "decompression", fifelse(has_seasonal_context, "seasonal", NA_character_))]
  notes_by_site[, rule_label := fifelse(
    has_limited_hours_note,
    "Exclude outside limited operating hours",
    fifelse(
      has_follow_up_note,
      "Review portal notes",
      "Requires manual review"
    )
  )]

  notes_by_site[, comments := fifelse(
    has_decompression_note,
    "Portal notes indicate decompression or a special operating change, so Occupied Beds* may not match the true census.",
    fifelse(
      has_limited_hours_note,
      "Blanks outside these operating hours are excluded from review.",
      fifelse(
        has_follow_up_note,
        note_summary,
        fifelse(
          has_seasonal_context,
          "Seasonal shelter context was identified in the DFSS source and may affect how blanks are interpreted.",
          "Blank latest counts remain after automated rules are applied and may require follow-up."
        )
      )
    )
  )]

  notes_by_site[, .(
    site_id,
    agency,
    site_name,
    population_group,
    exception_type,
    affects,
    blank_latest_count_treatment,
    occupied_calc_valid,
    special_condition_type,
    rule_label,
    comments,
    note_tags,
    hours_note_raw,
    operating_pattern,
    open_time,
    close_time,
    weekend_pattern,
    operating_hours_display
  )]
}

# The columns every return of this function carries, empty or not. Hoisted above the early
# return (Oct 6 2026) because the early return used to be a bare data.table() — no rows AND no
# columns — and the report chunk reads `site_label` off whatever comes back. September 2026 was
# the first month with no open-bed anomalies at all, so the render died on a table that was
# correct and shapeless. An empty result still has to answer `names()`.
# Types, not just names. The first attempt made every column character(0), which satisfied
# `site_label` and then failed one line later on format(prior_date, "%b %d, %Y") — format()
# on a character vector with a format string is an error. These types were read off
# monthly_2026_02, a month that does have anomalies, rather than guessed.
BED_ANOMALY_TYPES <- list(
  site_id = character(0), agency = character(0), site_name = character(0),
  population_group = character(0), site_label = character(0),
  prior_date = as.Date(character(0)), date = as.Date(character(0)),
  prior_available_beds = numeric(0), available_beds = numeric(0),
  open_bed_change = numeric(0), open_bed_change_abs = numeric(0),
  open_bed_change_pct = numeric(0),
  anomaly_type = character(0), metric_label = character(0),
  occupied_calc_valid = logical(0),
  special_condition_type = character(0), review_note = character(0)
)
BED_ANOMALY_COLS <- names(BED_ANOMALY_TYPES)

empty_bed_anomalies <- function() {
  data.table::as.data.table(BED_ANOMALY_TYPES)
}

summarize_bed_open_bed_anomalies <- function(site_daily_dt) {
  if (is.null(site_daily_dt) || nrow(site_daily_dt) == 0) {
    return(empty_bed_anomalies())
  }

  anomaly_cols <- BED_ANOMALY_COLS

  open_bed_anomalies <- data.table::copy(site_daily_dt)
  data.table::setorder(open_bed_anomalies, site_id, population_group, date)

  open_bed_anomalies[, `:=`(
    prior_date = shift(date),
    prior_available_beds = shift(available_beds)
  ), by = .(site_id, population_group)]

  open_bed_anomalies[, `:=`(
    day_gap = as.integer(date - prior_date),
    open_bed_change = available_beds - prior_available_beds
  )]

  open_bed_anomalies[, open_bed_change_abs := abs(open_bed_change)]
  open_bed_anomalies[, open_bed_change_pct := fifelse(
    !is.na(prior_available_beds) & prior_available_beds > 0,
    (open_bed_change / prior_available_beds) * 100,
    NA_real_
  )]
  open_bed_anomalies[, open_bed_change_pct_abs := abs(open_bed_change_pct)]

  open_bed_anomalies <- open_bed_anomalies[
    !is.na(prior_date) &
      day_gap == 1L &
      (
        open_bed_change_abs >= 100 |
          (open_bed_change_abs >= 50 & open_bed_change_pct_abs >= 50)
      )
  ]

  if (nrow(open_bed_anomalies) > 0) {
    open_bed_anomalies[, anomaly_type := fifelse(
      open_bed_change < 0,
      "Large drop in open beds",
      "Large increase in open beds"
    )]

    open_bed_anomalies[, review_note := fifelse(
      !is.na(special_condition_type) & special_condition_type == "decompression",
      "Special site context may affect interpretation of this change.",
      "Large day-over-day open-bed changes may reflect operational changes, reporting shifts, or source-data anomalies and should be reviewed."
    )]

    open_bed_anomalies[, `:=`(
      site_label = paste0(agency, ", ", site_name, " (", population_group, ")"),
      metric_label = "Open beds"
    )]

    open_bed_anomalies <- open_bed_anomalies[, ..anomaly_cols]
  } else {
    open_bed_anomalies <- empty_bed_anomalies()
  }

  date_span <- seq(min(site_daily_dt$date, na.rm = TRUE), max(site_daily_dt$date, na.rm = TRUE), by = "day")
  site_keys <- unique(site_daily_dt[, .(site_id, agency, site_name, population_group, shelter_type)])
  date_grid <- data.table::CJ(
    site_id = site_keys$site_id,
    population_group = site_keys$population_group,
    date = date_span,
    unique = TRUE
  )
  date_grid <- merge(
    date_grid,
    site_keys,
    by = c("site_id", "population_group"),
    all.x = TRUE,
    sort = FALSE
  )

  site_presence <- merge(
    date_grid,
    site_daily_dt[, .(
      site_id,
      population_group,
      date,
      capacity,
      available_beds,
      occupied_calc_valid,
      special_condition_type,
      reported_row = TRUE
    )],
    by = c("site_id", "population_group", "date"),
    all.x = TRUE,
    sort = FALSE
  )

  data.table::setorder(site_presence, site_id, population_group, date)
  site_presence[, present := !is.na(reported_row)]
  site_presence[, `:=`(
    prior_present = shift(present, fill = FALSE),
    prior_date = shift(date),
    prior_capacity = shift(capacity),
    prior_available_beds = shift(available_beds),
    prior_occupied_calc_valid = shift(occupied_calc_valid),
    prior_special_condition_type = shift(special_condition_type)
  ), by = .(site_id, population_group)]

  site_transition_anomalies <- site_presence[
    !is.na(prior_date) &
      shelter_type == "Existing Shelter" &
      ((present & !prior_present) | (!present & prior_present)) &
      abs(fifelse(present, capacity, prior_capacity)) >= 50
  ]

  if (nrow(site_transition_anomalies) > 0) {
    site_transition_anomalies[, `:=`(
      site_label = paste0(agency, ", ", site_name, " (", population_group, ")"),
      anomaly_type = fifelse(
        present,
        "Site added",
        "Site removed"
      ),
      metric_label = "Reported capacity",
      prior_available_beds = fifelse(present, 0, prior_capacity),
      available_beds = fifelse(present, capacity, 0),
      open_bed_change = fifelse(present, capacity, -prior_capacity),
      open_bed_change_abs = abs(fifelse(present, capacity, -prior_capacity)),
      open_bed_change_pct = fifelse(
        present,
        NA_real_,
        fifelse(!is.na(prior_capacity) & prior_capacity > 0, -100, NA_real_)
      ),
      occupied_calc_valid = fifelse(present, occupied_calc_valid, prior_occupied_calc_valid),
      special_condition_type = fifelse(present, special_condition_type, prior_special_condition_type),
      review_note = fifelse(
        present,
        "This shelter record was absent on the previous day and appears in today's bed file, which may reflect site activation, resumed reporting, or a source-data change.",
        "This shelter record appeared in the previous day's bed file but is absent today, which may reflect a removed row, a reporting gap, or a source-data change."
      )
    )]

    site_transition_anomalies[, transition_event_count := .N, by = .(site_id, population_group)]
    site_transition_anomalies <- site_transition_anomalies[transition_event_count == 1L]
    site_transition_anomalies[, transition_event_count := NULL]
    site_transition_anomalies <- site_transition_anomalies[, ..anomaly_cols]
  } else {
    site_transition_anomalies <- empty_bed_anomalies()
  }

  anomalies <- data.table::rbindlist(
    list(open_bed_anomalies, site_transition_anomalies),
    use.names = TRUE,
    fill = TRUE
  )

  if (nrow(anomalies) == 0) {
    # Four returns leave this function and every one of them is read for `site_label` by the
    # report. This is the one that fires in a month with no anomalies of either kind, which
    # September 2026 was; the other three are the degenerate inputs above.
    return(empty_bed_anomalies())
  }

  data.table::setorder(anomalies, -open_bed_change_abs, date, site_name)
  anomalies
}


read_bed_availability_data <- function(csv_path) {
  if (is.null(csv_path) || !nzchar(csv_path) || !file.exists(csv_path)) {
    warning("Bed availability CSV not found: ", csv_path)
    return(NULL)
  }

  dt <- data.table::fread(
    csv_path,
    select = c(
      "Date",
      "Population",
      "Shelter Type",
      "Capacity",
      "Shift Latest Count",
      "Site ID",
      "Site Name",
      "Agency",
      "Address",
      "Site Notes",
      "Shift 1 Notes",
      "Shift 2 Notes",
      "Shift 3 Notes"
    ),
    na.strings = c("", "NA")
  )

  setnames(
    dt,
    old = c(
      "Date",
      "Population",
      "Shelter Type",
      "Capacity",
      "Shift Latest Count",
      "Site ID",
      "Site Name",
      "Agency",
      "Address",
      "Site Notes",
      "Shift 1 Notes",
      "Shift 2 Notes",
      "Shift 3 Notes"
    ),
    new = c(
      "date",
      "population_raw",
      "shelter_type",
      "capacity",
      "shift_latest_count",
      "site_id",
      "site_name",
      "agency",
      "address",
      "site_notes",
      "shift_1_notes",
      "shift_2_notes",
      "shift_3_notes"
    )
  )

  dt[, date := as.Date(date, format = "%m/%d/%Y")]
  dt[, site_id := as.character(site_id)]
  dt[, agency := trimws(as.character(agency))]
  dt[, site_name := trimws(as.character(site_name))]
  dt[, site_notes := clean_bed_note_text(site_notes)]
  dt[, shift_1_notes := clean_bed_note_text(shift_1_notes)]
  dt[, shift_2_notes := clean_bed_note_text(shift_2_notes)]
  dt[, shift_3_notes := clean_bed_note_text(shift_3_notes)]
  dt[, capacity := parse_bed_numeric(capacity)]
  dt[, shift_latest_count := parse_bed_numeric(shift_latest_count)]
  dt[, population_group := normalize_bed_population(population_raw)]
  dt[, shelter_type := factor(trimws(shelter_type), levels = BED_AVAILABILITY_SHELTER_TYPE_ORDER)]
  dt[, latest_missing := is.na(shift_latest_count)]
  dt[, available_beds := fifelse(is.na(shift_latest_count), 0, shift_latest_count)]
  dt[, occupied_proxy := pmax(capacity - available_beds, 0)]

  dt[!is.na(date) & !is.na(population_group)]
}

summarize_bed_availability <- function(bed_dt, report_type, report_period = NULL, report_year = NULL) {
  if (is.null(bed_dt) || nrow(bed_dt) == 0) {
    return(NULL)
  }

  filtered <- if (identical(report_type, "all")) {
    copy(bed_dt)
  } else {
    filter_by_period(
      bed_dt,
      report_type = report_type,
      report_period = report_period,
      report_year = report_year,
      date_col = "date"
    )
  }

  if (nrow(filtered) == 0) {
    return(NULL)
  }

  site_exceptions <- infer_bed_site_exceptions(filtered)
  exceptions_dt <- data.table::as.data.table(site_exceptions)
  filtered[, site_id := as.character(site_id)]
  filtered[, agency := trimws(as.character(agency))]
  filtered[, site_name := trimws(as.character(site_name))]
  filtered[, population_group := as.character(population_group)]
  if (nrow(exceptions_dt) > 0) {
    filtered <- merge(
      filtered,
      exceptions_dt,
      by = c("site_id", "agency", "site_name", "population_group"),
      all.x = TRUE,
      sort = FALSE
    )
  } else {
    filtered[, `:=`(
      exception_type = NA_character_,
      affects = NA_character_,
      blank_latest_count_treatment = NA_character_,
      occupied_calc_valid = TRUE,
      special_condition_type = NA_character_,
      rule_label = NA_character_,
      comments = NA_character_
    )]
  }

  filtered[, latest_missing_requires_review := fifelse(
    !latest_missing,
    FALSE,
    fifelse(blank_latest_count_treatment == "exclude_for_limited_hours_site", FALSE, TRUE)
  )]

  period_start <- if (identical(report_type, "all")) min(filtered$date, na.rm = TRUE) else {
    get_period_start(report_type, report_period, report_year)
  }
  period_end <- if (identical(report_type, "all")) max(filtered$date, na.rm = TRUE) else {
    get_period_end(report_type, report_period, report_year)
  }

  population_daily <- filtered[, .(
    capacity = sum(capacity, na.rm = TRUE),
    available_beds = sum(available_beds, na.rm = TRUE),
    occupied_proxy = sum(occupied_proxy, na.rm = TRUE),
    site_rows = .N,
    missing_latest_sites = sum(latest_missing)
  ), by = .(date, population_group)]

  setorder(population_daily, date, population_group)

  population_summary <- population_daily[, .(
    observed_days = .N,
    avg_capacity = mean(capacity, na.rm = TRUE),
    avg_available_beds = mean(available_beds, na.rm = TRUE),
    avg_occupied_proxy = mean(occupied_proxy, na.rm = TRUE),
    avg_utilization_pct = mean(
      fifelse(capacity > 0, occupied_proxy / capacity * 100, NA_real_),
      na.rm = TRUE
    ),
    min_available_beds = min(available_beds, na.rm = TRUE),
    max_available_beds = max(available_beds, na.rm = TRUE),
    zero_bed_days = sum(available_beds == 0, na.rm = TRUE),
    days_le_5_beds = sum(available_beds <= 5, na.rm = TRUE),
    missing_latest_site_days = sum(missing_latest_sites, na.rm = TRUE)
  ), by = .(population_group)]

  population_summary[, population_group := factor(population_group, levels = BED_AVAILABILITY_GROUP_ORDER)]
  population_summary <- population_summary[order(population_group)]

  shelter_type_daily <- filtered[, .(
    capacity = sum(capacity, na.rm = TRUE),
    available_beds = sum(available_beds, na.rm = TRUE),
    occupied_proxy = sum(occupied_proxy, na.rm = TRUE),
    site_rows = .N,
    missing_latest_sites = sum(latest_missing)
  ), by = .(date, shelter_type)]

  setorder(shelter_type_daily, date, shelter_type)

  shelter_type_summary <- shelter_type_daily[, .(
    observed_days = .N,
    avg_capacity = mean(capacity, na.rm = TRUE),
    avg_available_beds = mean(available_beds, na.rm = TRUE),
    avg_occupied_proxy = mean(occupied_proxy, na.rm = TRUE),
    avg_utilization_pct = mean(
      fifelse(capacity > 0, occupied_proxy / capacity * 100, NA_real_),
      na.rm = TRUE
    ),
    min_available_beds = min(available_beds, na.rm = TRUE),
    max_available_beds = max(available_beds, na.rm = TRUE),
    zero_bed_days = sum(available_beds == 0, na.rm = TRUE),
    days_le_5_beds = sum(available_beds <= 5, na.rm = TRUE),
    missing_latest_site_days = sum(missing_latest_sites, na.rm = TRUE)
  ), by = .(shelter_type)]

  shelter_type_summary <- shelter_type_summary[order(shelter_type)]

  overall_daily <- filtered[, .(
    capacity = sum(capacity, na.rm = TRUE),
    available_beds = sum(available_beds, na.rm = TRUE),
    occupied_proxy = sum(occupied_proxy, na.rm = TRUE),
    site_rows = .N,
    missing_latest_sites = sum(latest_missing)
  ), by = .(date)]

  overall_summary <- overall_daily[, .(
    observed_days = .N,
    avg_capacity = mean(capacity, na.rm = TRUE),
    avg_available_beds = mean(available_beds, na.rm = TRUE),
    avg_occupied_proxy = mean(occupied_proxy, na.rm = TRUE),
    avg_utilization_pct = mean(
      fifelse(capacity > 0, occupied_proxy / capacity * 100, NA_real_),
      na.rm = TRUE
    ),
    min_available_beds = min(available_beds, na.rm = TRUE),
    max_available_beds = max(available_beds, na.rm = TRUE),
    zero_bed_days = sum(available_beds == 0, na.rm = TRUE),
    days_le_5_beds = sum(available_beds <= 5, na.rm = TRUE),
    missing_latest_site_days = sum(missing_latest_sites, na.rm = TRUE)
  )]

  site_daily <- filtered[, .(
    capacity = sum(capacity, na.rm = TRUE),
    available_beds = sum(available_beds, na.rm = TRUE),
    occupied_proxy = sum(occupied_proxy, na.rm = TRUE),
    latest_missing = any(latest_missing),
    occupied_calc_valid = all(is.na(occupied_calc_valid) | occupied_calc_valid),
    special_condition_type = {
      vals <- unique(stats::na.omit(special_condition_type))
      if (length(vals) == 0) NA_character_ else vals[[1]]
    }
  ), by = .(date, population_group, site_id, agency, site_name, shelter_type)]

  setorder(site_daily, population_group, agency, site_name, date)

  site_open_bed_anomalies <- summarize_bed_open_bed_anomalies(site_daily)

  missing_site_summary <- filtered[latest_missing_requires_review == TRUE, .(
    missing_latest_days = uniqueN(date),
    missing_latest_rows = .N,
    avg_capacity = mean(capacity, na.rm = TRUE),
    population_groups = paste(sort(unique(as.character(population_group))), collapse = ", "),
    missing_latest_date_labels = paste(format(sort(unique(date)), "%b %d"), collapse = ", ")
  ), by = .(site_id, site_name, agency)]

  if (nrow(missing_site_summary) > 0) {
    missing_site_summary[, site_label := paste0(agency, ", ", site_name, " (", population_groups, ")")]
    setorder(missing_site_summary, -missing_latest_days, site_name)
  }

  site_capacity_summary <- filtered[, .(
    beds = if (all(is.na(capacity))) NA_real_ else max(capacity, na.rm = TRUE)
  ), by = .(population_group, agency, site_name, shelter_type, address, site_id)]

  site_capacity_summary[, population_group := factor(population_group, levels = BED_AVAILABILITY_GROUP_ORDER)]
  setorder(site_capacity_summary, population_group, -beds, agency, site_name)

  observed_days <- uniqueN(filtered$date)
  days_in_period <- as.integer(period_end - period_start) + 1

  list(
    meta = list(
      source = "DFSS Shelter Bed Availability CSV",
      shift_metric = "Shift Latest Count",
      period_start = period_start,
      period_end = period_end,
      observed_days = observed_days,
      days_in_period = days_in_period,
      partial_period = observed_days < days_in_period,
      missing_latest_site_days = sum(filtered$latest_missing, na.rm = TRUE)
    ),
    population_daily = population_daily,
    population_summary = population_summary,
    shelter_type_daily = shelter_type_daily,
    shelter_type_summary = shelter_type_summary,
    overall_daily = overall_daily,
    overall_summary = overall_summary,
    site_daily = site_daily,
    site_open_bed_anomalies = site_open_bed_anomalies,
    missing_site_summary = missing_site_summary,
    site_capacity_summary = site_capacity_summary,
    site_exceptions = site_exceptions
  )
}
