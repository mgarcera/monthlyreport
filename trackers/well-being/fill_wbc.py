#!/usr/bin/env python3
"""Write one Well-Being Check Tracker per month from daily_figures.csv.

Each month is one file, rewritten as days are added: the grid is filled through
the latest date entered for that month, and that date is the report date in D2.
A finished month (September 2026) stops changing once its last day is in. Excel writes and saves the copy (as in the Daily Bed
Tracker) so formulas are recalculated and the file shows correct numbers in
previews that don't recalculate.

Rules adopted 2026-10-06:
- Rows 16 and 17 (ALL requested / completed) are senior + non-senior formulas for
  every day from 2026-09-29 on. September 1-28 keep the totals typed in the
  template, including days 11 and 24, where the typed totals disagree with their parts.
- The Day of Report table (B6:C7) reads the grid column for the date in D2,
  so each figure is entered once.

Field order in daily_figures.csv and in every request for figures is Mason's
(2026-10-10): non-senior requested, non-senior completed, senior requested,
senior completed, DFSS senior, then the four referral sources. It is the order
he reads them off the screen in, and the file was written senior-first until he
said so. Nothing in this script depends on column order — load_figures uses
DictReader — so the order exists only to match how the numbers arrive. Ask for
them in the same order; a reordered ask is how four numbers land in the wrong
four fields.

Usage:
    python3 fill_wbc.py                         # every month in daily_figures.csv
"""
import csv
import os
import shutil
import subprocess
from datetime import date

import openpyxl
from openpyxl.utils import get_column_letter as col

HERE = os.path.dirname(os.path.abspath(__file__))
TEMPLATE = os.path.join(HERE, "Well-Being Check Tracker 09.28.26.xlsx")
FIGURES = os.path.join(HERE, "daily_figures.csv")
OUT_DIR = os.path.join(HERE, "out")
SHEET = "WB SWB"
FORMULA_TOTALS_FROM = date(2026, 9, 29)

# Grid row for each figure; column B is day 1.
ROWS = {
    "senior_requested": 12, "senior_completed": 13,
    "nonsenior_requested": 14, "nonsenior_completed": 15,
    "dfss_senior": 21, "police": 22, "fire": 23, "buildings": 24, "other": 25,
}


def day_col(day):
    return col(day + 1)


def load_figures():
    with open(FIGURES) as f:
        return {date.fromisoformat(r.pop("date")): {k: int(v) for k, v in r.items()}
                for r in csv.DictReader(f)}


def applescript_list(rows):
    return "{" + ",".join("{" + ",".join('""' if v is None else str(v) for v in row) + "}"
                          for row in rows) + "}"


def fill(report, figures, template_ws, template_date):
    same_month = (report.year, report.month) == (template_date.year, template_date.month)

    def kept(r, day):
        # Template values survive only in the template's own month, before the first
        # day this script supplies.
        if same_month and (report.year, report.month, day) < (
                FORMULA_TOTALS_FROM.year, FORMULA_TOTALS_FROM.month, FORMULA_TOTALS_FROM.day):
            return template_ws.cell(r, day + 1).value
        return None

    grid = {}
    for key, r in ROWS.items():
        row = []
        for day in range(1, 32):
            try:
                d = date(report.year, report.month, day)
            except ValueError:
                row.append(None)
                continue
            row.append(figures[d][key] if d <= report and d in figures else kept(r, day))
        grid[r] = row

    lines = [f'set formula of range "D2" of ws to "=DATE({report.year},{report.month},{report.day})"']
    lines.append(f'set value of range "B12:AF15" of ws to {applescript_list([grid[r] for r in (12, 13, 14, 15)])}')
    lines.append(f'set value of range "B21:AF25" of ws to {applescript_list([grid[r] for r in (21, 22, 23, 24, 25)])}')
    for day in range(1, 32):
        c = day_col(day)
        typed16, typed17 = kept(16, day), kept(17, day)
        f16 = typed16 if typed16 is not None else f"=SUM({c}12,{c}14)"
        f17 = template_ws.cell(17, day + 1).value if same_month and kept(12, day) is not None else f"=SUM({c}13,{c}15)"
        lines.append(f'set formula of range "{c}16" of ws to "{f16}"')
        lines.append(f'set formula of range "{c}17" of ws to "{f17}"')
    for cell, r in (("B6", 12), ("C6", 13), ("B7", 14), ("C7", 15)):
        lines.append(f'set formula of range "{cell}" of ws to "=INDEX($B${r}:$AF${r},DAY($D$2))"')

    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, f"Well-Being Check Tracker {report.strftime('%B %Y')}.xlsx")
    shutil.copyfile(TEMPLATE, out_path)
    body = "\n    ".join(lines)
    script = f'''
tell application "Microsoft Excel"
    open POSIX file "{out_path}"
    set wb to active workbook
    set ws to worksheet "{SHEET}" of wb
    {body}
    calculate
    save wb
    close wb saving no
end tell
'''
    subprocess.run(["osascript", "-"], input=script, text=True, check=True)
    return out_path


def main():
    figures = load_figures()
    wb = openpyxl.load_workbook(TEMPLATE)
    ws = wb[SHEET]
    template_date = ws["D2"].value.date()

    latest = {}
    for d in figures:
        latest[(d.year, d.month)] = max(d, latest.get((d.year, d.month), d))
    for _, report in sorted(latest.items()):
        print("Wrote", fill(report, figures, ws, template_date), "through", report)


if __name__ == "__main__":
    main()
