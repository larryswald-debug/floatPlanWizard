"""Check FPW's page and exception registers. Run with Python 3 from any directory."""

import csv
import sys
from pathlib import Path, PurePosixPath


PAGE_COLUMNS = "template family route_pattern inventory access category implementation state_ids".split()
STATE_COLUMNS = "state_id kind scope source_files baseline verification".split()
CATEGORIES = {"A", "B", "C", "D", "exception"}
IMPLEMENTATIONS = {
    "shared-frame", "dedicated-map", "local-fix", "existing-layout",
    "homepage-control", "focused-form", "ancillary", "response-only",
}
KINDS = {"composition", "component", "media", "response", "local-fix", "known-limitation"}


def read_register(path, columns):
    """Return rows keyed by the first column, with the CSV line number for diagnostics."""
    rows = {}
    with path.open(encoding="utf-8", newline="") as stream:
        reader = csv.DictReader(stream, strict=True)
        if reader.fieldnames != columns:
            raise ValueError(f"{path.name} needs columns {', '.join(columns)}")
        for row in reader:
            location = f"{path.name}:{reader.line_num}"
            if None in row or any(row[col] is None for col in columns):
                raise ValueError(f"{location} has the wrong number of fields")
            for col in columns:
                if col != "state_ids" and not row[col].strip():
                    raise ValueError(f"{location} is missing {col}")
            key = row[columns[0]]
            if key in rows:
                raise ValueError(f"{location} duplicates {key}")
            rows[key] = (location, row)
    if not rows:
        raise ValueError(f"{path.name} has no entries")
    return rows


def check_file(root, value, location):
    path = PurePosixPath(value)
    if path.is_absolute() or ".." in path.parts or not (root / path).is_file():
        raise ValueError(f"{location} needs a repository-relative file that exists: {value}")


def check_registers(root):
    pages = read_register(root / "docs/layout-pages.csv", PAGE_COLUMNS)
    states = read_register(root / "docs/layout-exceptions.csv", STATE_COLUMNS)

    for location, state in states.values():
        if state["kind"] not in KINDS:
            raise ValueError(f"{location} has unknown kind {state['kind']}")
        for source in state["source_files"].split("|"):
            check_file(root, source, location)

    for template, (location, page) in pages.items():
        check_file(root, template, location)
        if page["category"] not in CATEGORIES:
            raise ValueError(f"{location} has unknown category {page['category']}")
        if page["implementation"] not in IMPLEMENTATIONS:
            raise ValueError(f"{location} has unknown implementation {page['implementation']}")
        if page["state_ids"]:
            for state_id in page["state_ids"].split("|"):
                if state_id not in states:
                    raise ValueError(f"{location} refers to unknown state {state_id}")

    print(f"Checked {len(pages)} page templates and {len(states)} state and exception records.")


if __name__ == "__main__":
    try:
        check_registers(Path(__file__).resolve().parents[1])
    except (csv.Error, OSError, ValueError) as error:
        sys.exit(str(error))
