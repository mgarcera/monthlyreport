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
      "Address"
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
      "Address"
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
      "address"
    )
  )

  dt[, date := as.Date(date, format = "%m/%d/%Y")]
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
    latest_missing = any(latest_missing)
  ), by = .(date, population_group, site_id, agency, site_name, shelter_type)]

  setorder(site_daily, population_group, agency, site_name, date)

  missing_site_summary <- filtered[latest_missing == TRUE, .(
    missing_latest_days = uniqueN(date),
    missing_latest_rows = .N,
    avg_capacity = mean(capacity, na.rm = TRUE),
    population_groups = paste(sort(unique(as.character(population_group))), collapse = ", ")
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
    missing_site_summary = missing_site_summary,
    site_capacity_summary = site_capacity_summary
  )
}
