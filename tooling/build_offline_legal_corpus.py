#!/usr/bin/env python3
"""Fail-closed validator for the MOEIN official-only legal corpus.

This tool intentionally does not download statutes from mirrors, aggregators,
blogs, or unofficial repositories. Legal text must be imported from an
identified official primary source and reviewed before it is marked
'official_verified'. See the corpus provenance fields in the JSON asset.
"""
from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / "assets" / "knowledge" / "legal_sources_fa.json"


def main() -> None:
    data = json.loads(TARGET.read_text(encoding="utf-8"))
    documents = data.get("documents", [])
    rejected = []
    for item in documents:
        if item.get("verification") != "official_verified":
            rejected.append(item.get("document_id", "<unknown>"))
            continue
        if not str(item.get("official_source_url", "")).startswith("https://"):
            rejected.append(item.get("document_id", "<unknown>"))
    if rejected:
        raise SystemExit(
            "Refusing to index unofficial or unverified legal text: "
            + ", ".join(rejected[:20])
        )
    print(
        f"Official-source legal corpus validated: {len(documents)} records. "
        "No mirror or aggregator content was downloaded."
    )


if __name__ == "__main__":
    main()
