#!/usr/bin/env python3
"""Read .xlsx files as text. Usage:
  python3 xlsx_dump.py FILE.xlsx                 # list sheets + first 50 rows of each
  python3 xlsx_dump.py FILE.xlsx --sheet Sheet1   # one sheet only
  python3 xlsx_dump.py FILE.xlsx --max-rows 500
  python3 xlsx_dump.py FILE.xlsx --json           # JSON output (values only)
"""
import argparse
import json
import sys

try:
    from openpyxl import load_workbook
except ImportError:
    sys.exit("openpyxl is not installed: pip install --break-system-packages openpyxl")


def cell(v):
    if v is None:
        return ""
    if isinstance(v, str):
        return v.replace("\t", " ").replace("\n", "\\n")
    return str(v)


def dims(ws):
    # read_only-листы без <dimension> в XML (файлы от некоторых генераторов)
    # бросают ValueError — тогда считаем размер полным проходом.
    try:
        return ws.calculate_dimension()
    except ValueError:
        return ws.calculate_dimension(force=True)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("file")
    p.add_argument("--sheet", default=None)
    p.add_argument("--max-rows", type=int, default=50)
    p.add_argument("--json", action="store_true")
    a = p.parse_args()

    wb = load_workbook(a.file, read_only=True, data_only=True)
    names = [a.sheet] if a.sheet else wb.sheetnames

    if a.json:
        out = {}
        for n in names:
            ws = wb[n]
            rows = []
            for i, row in enumerate(ws.iter_rows(values_only=True)):
                if i >= a.max_rows:
                    break
                rows.append([v for v in row])
            out[n] = rows
        print(json.dumps(out, ensure_ascii=False, default=str, indent=1))
        return

    print(f"file: {a.file}")
    print(f"sheets: {', '.join(wb.sheetnames)}")
    for n in names:
        ws = wb[n]
        print(f"\n=== {n} (dims: {dims(ws)}) ===")
        for i, row in enumerate(ws.iter_rows(values_only=True)):
            if i >= a.max_rows:
                print(f"... truncated at {a.max_rows} rows (use --max-rows)")
                break
            line = "\t".join(cell(v) for v in row)
            if line.strip():
                print(line)


if __name__ == "__main__":
    main()
