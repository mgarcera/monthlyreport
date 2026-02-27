#!/usr/bin/env Rscript

# End-to-end render: build data, render review HTML, render all-data bookdown.

library(here)

source(here("build_data.R"))
source(here("render_review.R"))
source(here("render_all.R"))
source(here("render_monthly.R"))
source(here("Weekly_Report/render_weekly.R"))
source(here("render_quarterly.R"))
