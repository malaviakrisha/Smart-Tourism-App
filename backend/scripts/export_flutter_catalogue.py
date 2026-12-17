"""Regenerate the Flutter offline index from the original local catalogue.

From backend/: python -m scripts.export_flutter_catalogue [--check]
"""
import argparse
import json
from pathlib import Path

from app.services.catalogue_search import destination_index


def source() -> str:
    def quote(value: str) -> str:
        return json.dumps(value, ensure_ascii=False).replace("$", r"\$")
    rows = "".join(
        f"  ({quote(name)}, {quote(region)}),\n"
        for name, region in destination_index()
    )
    return (
        "// Generated from backend/app/services/catalogue.py. Do not edit.\n"
        "// Regenerate from backend/: python -m scripts.export_flutter_catalogue\n"
        "const catalogueDestinations = <(String, String)>[\n"
        f"{rows}];\n"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    target = Path(__file__).resolve().parents[2] / "lib/services/catalogue_destinations.g.dart"
    generated = source()
    if args.check:
        if target.read_text(encoding="utf-8") != generated:
            parser.error("Destination suggestions are stale. Regenerate before shipping.")
    else:
        target.write_text(generated, encoding="utf-8")


if __name__ == "__main__":
    main()
