#!/usr/bin/env Rscript

# End-to-end render: build data, render review HTML, render all-data bookdown.

library(here)

source(here("R-scripts", "prepare", "build_data.R"))
source(here("R-scripts", "cadence", "render_review.R"))
source(here("R-scripts", "cadence", "render_all.R"))
source(here("R-scripts", "cadence", "render_monthly.R"))
source(here("R-scripts", "cadence", "render_weekly.R"))
source(here("R-scripts", "cadence", "render_quarterly.R"))
