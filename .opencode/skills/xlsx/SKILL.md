---
name: xlsx
description: Use when reading, creating, or editing Excel files (.xlsx, .xlsm, .xls) — dumping sheets to text, parsing tables, generating spreadsheets, or when the user mentions Excel, exel, таблица, книга, or spreadsheet. opencode's Read tool cannot open binary .xlsx files; this skill provides the xlsx_dump.py helper and openpyxl recipes instead.
---

# Excel (.xlsx) support

opencode's Read tool cannot open `.xlsx` (it is a binary zip container). Never
pass an `.xlsx` to Read — use the helper script or openpyxl snippets below.

Dependency: `openpyxl` (already installed; reinstall with
`pip install --break-system-packages openpyxl`).

## Reading

Helper script (same directory as this SKILL.md):

```bash
python3 .opencode/skills/xlsx/xlsx_dump.py FILE.xlsx                  # sheets + first 50 rows each
python3 .opencode/skills/xlsx/xlsx_dump.py FILE.xlsx --sheet "Лист1"  # one sheet
python3 .opencode/skills/xlsx/xlsx_dump.py FILE.xlsx --max-rows 1000  # more rows
python3 .opencode/skills/xlsx/xlsx_dump.py FILE.xlsx --json           # JSON values
```

For large files prefer `--max-rows` first, then re-run for the sheet you need.
For a targeted cell range or formulas, use openpyxl directly:

```python
from openpyxl import load_workbook
wb = load_workbook("FILE.xlsx", data_only=True)   # data_only=False → formulas
ws = wb["Sheet1"]
for row in ws.iter_rows(min_row=1, max_row=20, max_col=6, values_only=True):
    print(row)
```

## Writing

```python
from openpyxl import Workbook
wb = Workbook()
ws = wb.active
ws.title = "Data"
ws.append(["name", "qty", "price"])
ws.append(["widget", 3, 9.99])
ws.freeze_panes = "A2"
wb.save("out.xlsx")
```

Preserve formatting/other sheets of an existing file: load with
`load_workbook("FILE.xlsx")` (no `data_only`), modify, then `wb.save(...)`.
Note: `data_only=True` is read-only for cached values — do not save such a
workbook if the original formulas must be kept.

## Conversion to other formats

- CSV of one sheet: dump with the helper and pipe, or
  `python3 -c "..."` with openpyxl writing `csv.writer`.
- `.xls` (legacy): convert first — `libreoffice --headless --convert-to xlsx FILE.xls`.
