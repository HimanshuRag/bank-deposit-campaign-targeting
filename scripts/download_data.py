#!/usr/bin/env python3
"""Download and verify the UCI Bank Marketing dataset."""
from __future__ import annotations

import csv
import hashlib
import io
import json
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw" / "bank-additional-full.csv"
MANIFEST = ROOT / "data" / "reference" / "source_manifest.json"


def verify(content: bytes) -> int:
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    digest = hashlib.sha256(content).hexdigest()
    if digest != manifest["csv_sha256"]:
        raise ValueError(f"Checksum mismatch: expected {manifest['csv_sha256']}, got {digest}")
    reader = csv.reader(io.StringIO(content.decode("utf-8")), delimiter=";")
    header = next(reader)
    rows = sum(1 for _ in reader)
    if header != manifest["columns"] or rows != manifest["rows"]:
        raise ValueError("Unexpected schema or row count")
    return rows


def main() -> None:
    if RAW.exists():
        try:
            rows = verify(RAW.read_bytes())
            print(f"Existing file verified: {rows:,} rows")
            return
        except ValueError:
            print("Existing file failed verification; downloading again.")
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    request = urllib.request.Request(manifest["download_url"], headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(request, timeout=90) as response:
        outer = zipfile.ZipFile(io.BytesIO(response.read()))
    inner = zipfile.ZipFile(io.BytesIO(outer.read("bank-additional.zip")))
    content = inner.read("bank-additional/bank-additional-full.csv")
    rows = verify(content)
    RAW.parent.mkdir(parents=True, exist_ok=True)
    tmp = RAW.with_suffix(".tmp")
    tmp.write_bytes(content)
    tmp.replace(RAW)
    print(f"Downloaded and verified {rows:,} rows")


if __name__ == "__main__":
    main()
