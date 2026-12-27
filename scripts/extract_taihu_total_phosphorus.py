"""Extract total phosphorus and its source flags from the original Taihu workbook."""

import argparse
import csv
from decimal import Decimal, InvalidOperation
from pathlib import Path
from posixpath import normpath
from tempfile import NamedTemporaryFile
import xml.etree.ElementTree as ET
from zipfile import BadZipFile, ZipFile


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_WORKBOOK = PROJECT_ROOT / "data/raw/D06E70D3-E0EB-411E-8D42-81E0BF890A7E.xlsx"
OUTPUT_CSV = PROJECT_ROOT / "data/taihu_total_phosphorus.csv"
SHEET_NAME = "Sheet1"
NAMESPACES = {"x": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}
RELATIONSHIP_ID = "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id"
QUALITY_BY_COLOR = {
    None: "unmarked",
    "FF00B050": "outlier",
    "FFFF0000": "extreme",
}
CSV_HEADER = (
    "station_code", "sample_year", "sample_month", "total_phosphorus_raw",
    "unit", "quality_flag", "source_workbook", "source_cell",
)


def read_sheet(archive):
    workbook = ET.fromstring(archive.read("xl/workbook.xml"))
    sheet = workbook.find(f"x:sheets/x:sheet[@name='{SHEET_NAME}']", NAMESPACES)
    if sheet is None:
        raise ValueError(f"Workbook does not contain {SHEET_NAME}")

    relationships = ET.fromstring(archive.read("xl/_rels/workbook.xml.rels"))
    relationship_id = sheet.attrib[RELATIONSHIP_ID]
    target = next(
        (item.attrib["Target"] for item in relationships if item.get("Id") == relationship_id),
        None,
    )
    if target is None:
        raise ValueError(f"Could not locate the worksheet data for {SHEET_NAME}")
    sheet_path = target.lstrip("/") if target.startswith("/") else normpath(f"xl/{target}")
    return ET.fromstring(archive.read(sheet_path))


def cell_value(cell, strings):
    value = cell.findtext("x:v", namespaces=NAMESPACES)
    if cell.get("t") == "s":
        return strings[int(value)]
    if cell.get("t") == "inlineStr":
        return "".join(part.text or "" for part in cell.findall(".//x:t", NAMESPACES))
    return value


def extract(workbook_path):
    with ZipFile(workbook_path) as archive:
        sheet = read_sheet(archive)
        styles = ET.fromstring(archive.read("xl/styles.xml"))
        strings = []
        if "xl/sharedStrings.xml" in archive.namelist():
            shared_strings = ET.fromstring(archive.read("xl/sharedStrings.xml"))
            strings = [
                "".join(part.text or "" for part in item.findall(".//x:t", NAMESPACES))
                for item in shared_strings
            ]

    fonts = styles.findall("x:fonts/x:font", NAMESPACES)
    cell_formats = styles.findall("x:cellXfs/x:xf", NAMESPACES)
    rows = sheet.findall("x:sheetData/x:row", NAMESPACES)
    header_cells = {cell.get("r"): cell_value(cell, strings) for cell in rows[0]}
    expected_headers = {"B1": "年份", "C1": "月份", "D1": "观测站代码", "R1": "总磷(mg/L)"}
    for address, label in expected_headers.items():
        if header_cells.get(address) != label:
            raise ValueError(f"{SHEET_NAME}!{address} should read {label!r}")

    records = []
    months_by_station = {}
    for row in rows[1:]:
        row_number = row.attrib["r"]
        cells = {cell.get("r"): cell for cell in row}
        station, year, month, phosphorus = (cells[f"{col}{row_number}"] for col in "DBCR")
        station_code = cell_value(station, strings)
        period = (int(cell_value(year, strings)), int(cell_value(month, strings)))
        if not station_code:
            raise ValueError(f"Missing station code at {SHEET_NAME}!D{row_number}")
        months = months_by_station.setdefault(station_code, set())
        if period in months:
            raise ValueError(f"Duplicate observation for {station_code}, {period[0]}-{period[1]:02}")
        months.add(period)

        address = f"{SHEET_NAME}!{phosphorus.attrib['r']}"
        # Keep the XML numeric text intact. Decimal validates it without a float round trip.
        raw_value = phosphorus.findtext("x:v", namespaces=NAMESPACES)
        if phosphorus.get("t", "n") != "n" or phosphorus.find("x:f", NAMESPACES) is not None:
            raise ValueError(f"Expected a numeric observation at {address}")
        if raw_value is None or not Decimal(raw_value).is_finite():
            raise ValueError(f"Missing or non-finite total phosphorus at {address}")

        cell_format = cell_formats[int(phosphorus.get("s", "0"))]
        font = fonts[int(cell_format.attrib["fontId"])]
        color = font.find("x:color", NAMESPACES)
        color_code = None if color is None else color.get("rgb", "").upper()
        if color_code not in QUALITY_BY_COLOR:
            raise ValueError(f"Unrecognized font color at {address}")
        records.append((
            station_code, *period, raw_value, "mg/L", QUALITY_BY_COLOR[color_code],
            workbook_path.name, address,
        ))

    expected_months = {(year, month) for year in range(2007, 2016) for month in range(1, 13)}
    if len(months_by_station) != 8 or any(
        months != expected_months for months in months_by_station.values()
    ):
        raise ValueError("Expected eight stations with one observation per month in 2007–2015")
    return records


def write_csv(records):
    # Write next to the destination so a failed extraction never leaves a partial CSV.
    with NamedTemporaryFile(
        mode="w", encoding="utf-8", newline="", dir=OUTPUT_CSV.parent, delete=False,
    ) as temporary:
        temp_path = Path(temporary.name)
        try:
            writer = csv.writer(temporary, lineterminator="\n")
            writer.writerow(CSV_HEADER)
            writer.writerows(records)
            temporary.close()
            temp_path.replace(OUTPUT_CSV)
        finally:
            temp_path.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workbook", type=Path, nargs="?", default=DEFAULT_WORKBOOK,
                        help="path to the original Science Data Bank .xlsx workbook")
    args = parser.parse_args()
    try:
        records = extract(args.workbook)
        write_csv(records)
    except (OSError, ValueError, BadZipFile, ET.ParseError, InvalidOperation, KeyError,
            IndexError) as error:
        parser.exit(1, f"Extraction failed: {error}\n")
    print(f"Extracted {len(records)} records to {OUTPUT_CSV}")


if __name__ == "__main__":
    main()
