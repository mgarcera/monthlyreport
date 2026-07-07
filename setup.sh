#!/bin/bash
# One-time environment setup for the report pipeline.
# Exists because rebuilding this by hand cost a full evening on 2026-04-28.
set -euo pipefail

command -v brew >/dev/null 2>&1 || /bin/bash -c \
  "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
command -v pandoc >/dev/null 2>&1 || brew install pandoc
command -v Rscript >/dev/null 2>&1 || brew install --cask r

Rscript -e 'p <- c("bookdown","tidyverse","knitr","kableExtra");
  n <- p[!p %in% rownames(installed.packages())];
  if (length(n)) install.packages(n, repos = "https://cloud.r-project.org")'

echo "Ready. Render with: Rscript R-scripts/cadence/render_monthly.R"
