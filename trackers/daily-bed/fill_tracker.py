#!/usr/bin/env python3
"""Fill the Daily Bed Tracker from the DFSS shelter bed availability export.

Python computes every number; Microsoft Excel writes them into a copy of the
template and saves it. Excel does the save because openpyxl drops the
Available vs Occupied chart on Summary, and because Excel recalculates the
totals so the file shows correct numbers in previews that don't recalculate.

Either DFSS export works: the full history file, the today-only file, or both at once
(see EXPORT_GLOBS below).

Usage:
    python3 fill_tracker.py                    # every export in this folder, its latest date
    python3 fill_tracker.py --date 2026-09-29  # a specific report date
"""
import argparse
import csv
import glob
import os
import re
import shutil
import subprocess
import sys
from datetime import date, datetime

import openpyxl

HERE = os.path.dirname(os.path.abspath(__file__))
TEMPLATE = os.path.join(HERE, "Daily Bed Tracker September_Update.xlsx")
SITE_MAP = os.path.join(HERE, "site_map.csv")
OUT_DIR = os.path.join(HERE, "out")

FIRST_ROW, LAST_ROW = 7, 78  # Table2 program rows on Daily
SHIFTS = ["Shift 1 Count", "Shift 2 Count", "Shift 3 Count"]
# Occupied = Max Capacity - available beds on the 8am shift, per the Daily sheet's
# own header "Occupied Beds (Full Month) Capacity-AB Second Shift".
OCCUPIED_SHIFT = "Shift 2 Count"
# A site with no 8am count is left blank: its beds stay in Total Beds but count as
# neither occupied nor available. Chosen 2026-09-29 over "count as full" (overstates
# sites that just didn't report) and "drop from Total Beds" (changes the denominator
# day to day). Row 39 has not reported since 2026-06-17 and is kept on the same rule.


def count(s):
    s = (s or "").replace(",", "").strip()
    return int(s) if s else None


# DFSS publishes the same data under two names, and the Daily sheet's occupied grid needs
# every day of the month, not just today (2026-10-21):
#   DFSS_Shelter_Bed_Availability_<yyyymmdd>.csv  - every day since 2025-04-22, ~12MB
#   Shelter_Bed_Availability_-_Today_<yyyymmdd>.csv - today only, 73 rows, ~25KB
# A today-only export on its own would blank days 1 through yesterday. So every export in
# this folder is read, oldest name-date first, and a later file wins for any (site, date) it
# carries. One full export is the base and STAYS here; today-only files stack on top of it.
# Retire to old/ only when a new full export arrives - retiring the base leaves the stack
# with no history. Superseded exports in old/ are not globbed.
EXPORT_GLOBS = ("DFSS_Shelter_Bed_Availability_*.csv", "Shelter_Bed_Availability_-_Today_*.csv")


def exports():
    """Every export in this folder, oldest first by the date in its filename (mtime breaks ties)."""
    found = []
    for pattern in EXPORT_GLOBS:
        for path in glob.glob(os.path.join(HERE, pattern)):
            m = re.search(r"(\d{8})\.csv$", os.path.basename(path))
            stamp = datetime.strptime(m.group(1), "%Y%m%d").date() if m else date.min
            found.append((stamp, os.path.getmtime(path), path))
    if not found:
        sys.exit("No bed availability export in " + HERE + " (superseded ones are in old/).\n"
                 "Expected one of: " + ", ".join(EXPORT_GLOBS))
    return [path for _, _, path in sorted(found)]


def newest_export():
    return exports()[-1]


def load_export(path):
    """{(site_id, date): row}"""
    out = {}
    with open(path, newline="", encoding="utf-8-sig") as f:
        for r in csv.DictReader(f):
            d = datetime.strptime(r["Date"], "%m/%d/%Y").date()
            out[(r["Site ID"], d)] = r
    return out


def load_exports(paths):
    """load_export over several files; a later file wins for any (site, date) it carries."""
    out = {}
    for path in paths:
        out.update(load_export(path))
    return out


def applescript_list(rows):
    def cell(v):
        return '""' if v is None else str(v)
    return "{" + ",".join("{" + ",".join(cell(v) for v in row) + "}" for row in rows) + "}"


def fill(report, export, site_by_row, capacity):
    """Write out/Daily Bed Tracker <report>.xlsx; return its path and the warnings."""
    warnings = []
    shifts, occupied = [], []
    for r in range(FIRST_ROW, LAST_ROW + 1):
        sid = site_by_row.get(r, "")
        today = export.get((sid, report))
        shifts.append([count(today[s]) if today else None for s in SHIFTS])
        month = []
        for day in range(1, 32):
            try:
                d = report.replace(day=day)
            except ValueError:  # day 31 in a 30-day month
                month.append(None)
                continue
            row = export.get((sid, d)) if d <= report else None
            avail = count(row[OCCUPIED_SHIFT]) if row else None
            if avail is None:
                month.append(None)
                continue
            occ = capacity[r] - avail
            if occ < 0:
                warnings.append(f"row {r}, {d}: 8am available ({avail}) exceeds sheet capacity ({capacity[r]})")
            month.append(occ)
        occupied.append(month)
        if today is None:
            warnings.append(f"row {r}: no report from site {sid} on {report}")
        elif today[OCCUPIED_SHIFT] == "":
            warnings.append(f"row {r}: site {sid} has no 8am count on {report}")

    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, f"Daily Bed Tracker {report.isoformat()}.xlsx")
    shutil.copyfile(TEMPLATE, out_path)

    # Summary occupied cells read today's column on Daily, so nothing is copied by hand.
    # Rows 80-85 are occupied totals by population, 89-91 by shelter type.
    summary = {f"E{10 + i}": f"=INDEX(Daily!$N${80 + i}:$AR${80 + i},DAY(Daily!$C$5))" for i in range(6)}
    summary["E16"] = "=SUM(E10:E15)"
    summary.update({f"E{20 + i}": f"=INDEX(Daily!$N${89 + i}:$AR${89 + i},DAY(Daily!$C$5))" for i in range(3)})
    summary_lines = "\n".join(
        f'    set formula of range "{a}" of worksheet "Summary" of wb to "{f}"' for a, f in summary.items())

    script = f'''
tell application "Microsoft Excel"
    open POSIX file "{out_path}"
    set wb to active workbook
    set formula of range "C5" of worksheet "Daily" of wb to "=DATE({report.year},{report.month},{report.day})"
    set value of range "K{FIRST_ROW}:M{LAST_ROW}" of worksheet "Daily" of wb to {applescript_list(shifts)}
    set value of range "N{FIRST_ROW}:AR{LAST_ROW}" of worksheet "Daily" of wb to {applescript_list(occupied)}
{summary_lines}
    calculate
    save wb
    close wb saving no
end tell
'''
    subprocess.run(["osascript", "-"], input=script, text=True, check=True)
    return out_path, warnings


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--csv", default=None)
    ap.add_argument("--date", default=None, help="YYYY-MM-DD; defaults to the export's latest date")
    ap.add_argument("--from", dest="start", default=None,
                    help="YYYY-MM-DD; one tracker per day from here through --date")
    args = ap.parse_args()

    # Without --csv, every export in the folder is stacked (see EXPORT_GLOBS); with it,
    # only that one file is read, so a single today-only CSV passed by hand still blanks
    # the rest of the month.
    csv_paths = [args.csv] if args.csv else exports()
    export = load_exports(csv_paths)
    last = (date.fromisoformat(args.date) if args.date
            else max(d for _, d in export))
    first = date.fromisoformat(args.start) if args.start else last

    with open(SITE_MAP) as f:
        site_by_row = {int(o["sheet_row"]): o["site_id"] for o in csv.DictReader(f)}

    ws = openpyxl.load_workbook(TEMPLATE, read_only=True)["Daily"]
    capacity = {r: ws.cell(r, 10).value for r in range(FIRST_ROW, LAST_ROW + 1)}

    print("export: " + ", ".join(os.path.basename(p) for p in csv_paths))
    report = first
    while report <= last:
        out_path, warnings = fill(report, export, site_by_row, capacity)
        print(f"Wrote {out_path}")
        for w in warnings:
            print("  warning:", w)
        report = date.fromordinal(report.toordinal() + 1)
    report = last

    # Email to the project manager: copied to the clipboard for pasting, and the file
    # revealed in Finder so it can be dragged in as the attachment.
    email = (f"Hi Sarah,\n\nAttached is the Daily Bed Tracker for "
             f"{report.strftime('%B')} {report.day}, {report.year}. Thanks!\n\nBest,\nMason")
    subprocess.run(["pbcopy"], input=email, text=True, check=True)
    subprocess.run(["open", "-R", out_path], check=True)
    print("\nEmail copied to clipboard:\n")
    print(email)


if __name__ == "__main__":
    main()
