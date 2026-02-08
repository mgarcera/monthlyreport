# STAR Monthly Report - Bookdown

## What's Included

- `index.Rmd` - Cover page and introduction
- `01-about.Rmd` - About section with data sources
- `02-month-at-glance.Rmd` - Service request volume overview
- `03-shelter-requests.Rmd` - Detailed shelter request analysis
- `04-capacity-analysis.Rmd` - Bed utilization metrics
- `05-improvements.Rmd` - Planned improvements
- `style.css` - Custom STAR branding
- `_bookdown.yml` - Bookdown configuration
- `_output.yml` - Output format settings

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

### 3. Build the Book

In RStudio, run:

```r
bookdown::render_book("index.Rmd", "bookdown::gitbook")
```

This will create an HTML version in the `outputs/` folder.

### 4. View the Output

After rendering, look in the `outputs/` folder:
- Open `outputs/index.html` in your web browser
- Navigate through sections using the sidebar

## Building PDF Version

To create a PDF:

```r
bookdown::render_book("index.Rmd", "bookdown::pdf_book")
```

Note: This requires LaTeX installation. For easier PDF generation, consider:
- TinyTeX: `tinytex::install_tinytex()` in R
- Or install full TeX distribution

## How to Update for Each Month

### 1. Update Date Variables

In `index.Rmd`, change:

```r
report_month <- "February"  # Change this
report_year <- 2025
```

### 2. Add Your Data Files

Create a `data/` folder structure:

```
data/
  february_2025/
    shelter_requests.csv
    swb_requests.csv
    crisis_requests.csv
    bed_tracker.csv
```

### 3. Update Data Loading Code

In each chapter, replace the sample data with actual CSV loading:

```r
# Replace this:
# shelter_outcomes <- tibble(...)

# With this:
shelter <- read_csv("data/february_2025/shelter_requests.csv")
shelter_outcomes <- shelter %>%
  filter(Status == "Closed") %>%
  count(Answer, name = "Count")
```

### 4. Add Your Narratives

Between the R code chunks, add interpretive text:

```markdown
## How Quickly We Responded

```{r analysis}
# R code generates tables/charts
```

[ADD NARRATIVE]

The data shows that capacity constraints...
Field teams reported...
This shows a significant shift from...

```{r another-chart}
# More R analysis
```

[MORE NARRATIVE]
```

### 5. Rebuild

```r
bookdown::render_book("index.Rmd", "bookdown::gitbook")
```

## Customization

### Change Colors

Edit `style.css` and update the CSS variables:

```css
:root {
  --star-blue: #366092;  /* brand color */
  --star-light-blue: #5a9fd4;
}
```

### Add/Remove Sections

Edit `_bookdown.yml` and update the `rmd_files` list:

```yaml
rmd_files: [
  "index.Rmd",
  "01-about.Rmd",
  "02-new-section.Rmd",  # Add new sections here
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
bookdown::render_book("index.Rmd","bookdown::gitbook")
```

KEY TAKEWAY: The workflow is always Edit `.Rmd` -> Re-render -> push

HTML files may be leftover after re-rendering. Make sure to delete stale files. 
