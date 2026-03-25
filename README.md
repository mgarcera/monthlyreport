# STAR Reports - Bookdown

## What's Included

- `cadence_reports/weekly/` - Weekly report bookdown project
- `cadence_reports/monthly/` - Monthly report bookdown project
- `cadence_reports/quarterly/` - Quarterly report bookdown project
- `R-scripts/utils/` - Shared scripts
- `data/` - Shared data folders (cadence-specific subfolders)
- `assets-root/style-root.css` - Custom STAR branding
- `assets-root/fonts-root/` - Custom fonts
- `assets-root/book.bib` - Bibliography
- `R-scripts/prepare/build_data.R` - Builds shared report data used by all cadences
- `R-scripts/cadence/render_weekly.R` / `R-scripts/cadence/render_monthly.R` / `R-scripts/cadence/render_quarterly.R` - Render scripts

## Prerequisites

You need R and RStudio installed on your computer.

### Install R
- Windows: https://cran.r-project.org/bin/windows/base/
- Mac: https://cran.r-project.org/bin/macosx/
- Linux: https://cran.r-project.org/

### Install RStudio
- Download from: https://posit.co/download/rstudio-desktop/

## Setup Instructions

### 1. Install Required Packages

Open RStudio and run:

```r
install.packages(c("bookdown", "tidyverse", "knitr", "kableExtra"))
```

### 2. Open the Project

1. Download/copy the `star-bookdown` folder to your computer
2. In RStudio: File → Open Project
3. Navigate to `star-bookdown` folder
4. Open the `.Rproj` file (you may need to create one)

Or simply set your working directory:

```r
setwd("path/to/star-bookdown")
```

### 3. Build the Report

In RStudio, run:

```r
source("R-scripts/prepare/build_data.R")
source("R-scripts/cadence/render_weekly.R")
```

This will create an HTML version in `cadence_reports/weekly/_book/`.

### 4. View the Output

After rendering, look in the `cadence_reports/weekly/_book/` folder:
- Open `cadence_reports/weekly/_book/index.html` in your web browser
- Navigate through sections using the sidebar

## Building PDF Version

To create a PDF:

```r
bookdown::render_book("cadence_reports/weekly/weekly-index.Rmd", "bookdown::pdf_book")
```

Note: This requires LaTeX installation. For easier PDF generation, consider:
- TinyTeX: `tinytex::install_tinytex()` in R
- Or install full TeX distribution

## How to Update Each Cadence

### 1. Update Defaults

In `R-scripts/utils/mainconfig.R`, set:

```r
RAW_CSV_PATH <- "/path/to/your.csv"
REPORT_YEAR <- 2026
REPORT_PERIOD_WEEKLY <- 1
REPORT_PERIOD_MONTHLY <- 1
REPORT_PERIOD_QUARTERLY <- 1
```

### 2. Optional: Override a Cadence Period

In `cadence_reports/weekly/weeklyconfig.R`, `cadence_reports/monthly/monthlyconfig.R`, or `cadence_reports/quarterly/quarterlyconfig.R`:

```r
REPORT_PERIOD_OVERRIDE <- 4  # overrides the default for that cadence only
```

### 3. Build Data + Render

```r
source("R-scripts/prepare/build_data.R")
source("R-scripts/cadence/render_weekly.R")   # or render_monthly.R / render_quarterly.R
```

## Customization

### Change Colors

Edit `assets-root/style-root.css` and update the CSS variables:

```css
:root {
  --star-blue: #366092;  /* brand color */
  --star-light-blue: #5a9fd4;
}
```

### Add/Remove Sections

Edit the cadence-specific `_bookdown.yml` and update the `rmd_files` list:

```yaml
rmd_files: [
  "weekly-index.Rmd",
  "weekly-01-week-at-a-glance.Rmd",
  "weekly-02-new-section.Rmd",  # Add new sections here
  ...
]
```

Then create the corresponding `.Rmd` file.

## Tips

1. **Keep R chunks focused** - One analysis per chunk
2. **Use descriptive chunk names** - `{r shelter-summary}` not `{r chunk1}`
3. **Set `echo=FALSE`** - Hides code, shows only output
4. **Use inline R code** - `` `r variable` `` to insert calculated values in text
5. **Cache long computations** - Add `cache=TRUE` to chunk options

## Collaboration Workflow

**Git**
- Commit contents
- Merge and render

NOTE: HTML files are generated output from bookdown. They won't update automatically when editing the `.Rmd` files. The book needs to be re-rendered to regenerate them. In RStudio:

```
source("R-scripts/prepare/build_data.R")
source("R-scripts/cadence/render_weekly.R")
```

KEY TAKEWAY: The workflow is always Edit `.Rmd` -> Re-render -> push

HTML files may be leftover after re-rendering. Make sure to delete stale files. 
