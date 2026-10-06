# REPORT_STANDARDS.md

Every rule below is a correction Mason issued during the April 2026 or June 2026
report sessions. None of them should ever need to be made twice. Agents: check
the rendered HTML **and** PDF against this list before presenting anything.
When Mason issues a new styling correction, append it here in the same session.

**Scope rule: every styling change applies to BOTH monthly and quarterly
reports unless explicitly stated otherwise.** (Apr 29)

## Layout & containers

- All tables and charts sit inside containers. Decision / interpretation /
  limits callouts are inline within the container, placed **below** their
  chart or capsule — never above. (Apr session, PDF review pass)
- Section headers do **not** get containers; intro sections need no containers
  once the full-container layout is applied.
- Bar-chart legends: outline legend to the **right** of the chart. Bottom and
  top placements were both tried and reverted — they squish the bars. (Apr 29)
- Long outcome labels (e.g. "Shelter relocation denied, client already in
  shelter, no safety concerns") must **wrap** so they don't compress the time
  axis. (Apr 29)
- Heatmap x-axis values must not crowd; group/thin tick labels when dense
  (seen in the quarterly senior well-being / crisis closures heatmap). (Apr 29)
- Keep spacing tight between a capsule and the table that follows it (the
  citywide-points-map ↔ interpretation-limits gap was flagged twice).

## Color

- Chart-slider "drag me" handles: **pale blue**. (Apr 29)
- Shelter chart dropdowns: **pale blue**, monthly and quarterly. (Apr 29)
- Bed buttons in Bed Availability → By Group: **occupied = red, open = green**.
  (Jun 20 — supersedes the earlier Apr 29 pale-blue rule for these buttons.)
- Occupied/open bed button **positions** were swapped in the interactive
  charts (Jun 20) — preserve the current order.
- "PDF NOTE" callout containers: **bold blue**, not gray. (Jun 20)
- "Why families are filtered out" box: **gray**, not blue; placed **below**
  the Open Beds by Group capsule. (Jun 20 — was flagged three times; verify.)
  **PDF-only by design** — it renders behind `!is_html_output()`; the HTML
  book covers this with the interactive group toggle. Do not flag its absence
  from HTML as a regression. (Verified Jul 7.)

## Typography & rendering

- Body text is one uniform size everywhere — the "What we make of variances"
  copy shipped oversized once. (Apr 29)
- Markdown must actually render in demographic labels (men, men and women,
  youth, low barrier) — no literal asterisks. (Jun 20)

## Content structure

- "What we make of variances" is broken down by capsule type — Large Variances,
  Shelters that Missed Bed Counts, etc. — with an explanation for **every**
  variance type, and large variances are **shelter-specific**. (Apr 29 + Jun 20)
- Shelters that Miss Bed Counts: include the one-paragraph explanation of how
  the tags are created. (Jun 20)
- Shelter Placements section sits **after Bed Availability**; in the funnel,
  "closed shelter requests" must specify what the closed outcomes were. (Jun 20)
- New sections follow the standard tab format used elsewhere, and scoped
  content must actually be moved into the tabs — twice, content ended up
  dumped in "Intro" instead. Verify tab contents. (Jun 20)
- New sections get a temporary blue "NEW" badge in the **large section
  header** (not the small one), HTML and PDF, so stakeholders can see what
  changed. Removal is Mason's call each cycle — ask, don't assume. (Jun 20;
  Jul 7: he chose to keep the Shelter Placements badge for another cycle;
  Aug 4: retired it for the July book after two shipped cycles.)
  When adding the badge back for a future section, emit **only** the badge in
  the raw-LaTeX span — the retired markup repeated the section title inside
  `\mbox{...}`, so the June PDF chapter heading read "Shelter Placements
  Shelter Placements NEW". The HTML was unaffected. (Aug 4)

## Filenames

- PDF/TeX outputs are stamped with the report period at render time
  (`star-monthly-report-YYYY-MM.pdf`, `star-quarterly-report-YYYY-Qn.pdf`) —
  implemented Jul 7 in the two stakeholder render scripts plus the
  `pdfFilename` config in both index Rmds. `book_filename` in `_bookdown.yml`
  stays undated. Verify the rendered PDF name matches the report period.

## Data integrity

- Verify every section's date window matches the report period. Known bug:
  quarterly "missed bed counts" silently dropped months that had appeared in
  the prior monthly run. (Jun 20)
- **Check the Salesforce export schema every cycle before trusting a build.**
  The July 2026 export changed contents without changing column *positions*,
  so the positional read in `SR_FQ_Reshape.R` succeeded and the failure was
  silent until render: `wo_tc` arrived as full type names instead of
  TBC/TBH/TBG/TBA/TBE, which made the SLA join produce 100% NA compliance,
  and cols 8/9 switched from State Plane XCoord/YCoord to WGS84
  Latitude/Longitude — with the axis order flipped. `normalize_export_schema()`
  now folds both variants onto the canonical contract. If a new type name
  appears it warns rather than silently dropping through; add it to
  `TYPE_NAME_TO_CODE`. (Aug 4)
- Validate any pipeline change by rebuilding a **prior** period and diffing it
  against that period's archived `data/processed/periods/*.rds`. The Aug 4
  normalization was confirmed by rebuilding June 2026 to a byte-identical
  compliance summary. (Aug 4)
- **A prior-period rebuild will not reproduce the closed / in-progress split,
  and that is not a bug.** Salesforce `Status` is a live field with no
  historical snapshot, so work orders keep closing after the export that
  shipped the book. Rebuilding June and July on the Sep 4 exports moved 600 and
  296 shelter requests respectively out of In Progress into Closed, while the
  work-order totals and the compliance summary stayed identical. Diff
  `compliance_summary` and the per-type totals; expect `demand_by_type_status`
  to drift. (Sep 4)
- **Columns are located by header name, not position** (`CANONICAL_COLUMNS` in
  `SR_FQ_Reshape.R`, Sep 4). A renamed column now stops the build with the file
  name and the aliases tried, instead of silently reading the wrong field the
  way the July positional read did. When Salesforce renames a column, add the
  new name to the alias vector rather than reordering anything.
- **The Salesforce input is a list, one export per quarter** (`RAW_CSV_PATHS`,
  Sep 4). Files are listed oldest first and the file listed **last** wins where
  a work order appears in two of them; repeat answers inside a single file are
  left alone for the pivot to collapse. Each build logs every file's row count,
  work-order count and date span — read that log before trusting the book, as a
  mislabeled export shows up there and nowhere else. (Sep 4: the first three
  exports were labeled Q1/Q2/Q3 but Q1 held Jul 1–Aug 25.)
- **Compliance is measured on closed cases; open cases are named, never scored.** (Sep 10)
- **A summariser returns the same columns and types whether or not it found
  anything.** (Oct 6) September 2026 was the first month with no large open-bed
  changes, and `summarize_bed_open_bed_anomalies` answered that with a bare
  `data.table()` — no rows and no columns. The report chunk reads `site_label`
  off whatever comes back and does not check first, so the render died on a
  result that was arithmetically correct. Three of that function's four returns
  had the same hole. Types matter as much as names: the first fix made every
  column `character(0)`, which got past `site_label` and then failed one line
  later on `format(prior_date, "%b %d, %Y")`. Read the shape off a period that
  does have rows rather than guessing it — `monthly_2026_02` was the one used
  here. The empty case is the one nobody renders until the month it happens.
- **Quarterly ship copies carry the year**, matching the monthlies:
  `Qn YYYY Report (Interactive).html` / `(Static).pdf`. Q1 and Q2 2026 were
  renamed on Oct 6; without the year, next October's Q3 lands on this year's
  filename. (Oct 6)
  An in-progress request has no closure to measure. Scoring its age so far
  counted every open request as non-compliant and put the August 2026 book at
  86.8% non-compliant for shelter when, among *closed* shelter requests, 78.4%
  had missed the 20-hour standard and 21.6% had met it. `default_compliance_summary` now filters to
  closed, and `default_open_summary` counts the still-open per type; the
  Compliance chapter prints the tiers over closed cases and a sentence beneath
  the table naming the open ones. The data map uses the same definition (the
  response-time bar: met / missed / still open), so the two products cannot
  disagree on the word.
- Never quote client/case-level data into chat, commits, or filenames.
