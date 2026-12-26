#!/usr/bin/env python3
"""Verify additional actual XCTest screenshots; keep every original artifact."""
import json
from pathlib import Path
import re
import shutil
import sys
from normalize_screenshots import png_size

EXPECTED = {
    "dashboard-light", "constitution-light", "knowledge-light", "teaching-light",
    "palpation-light", "history-empty-light", "archive-empty-light",
    "dashboard-dark-large", "capture-dark-large", "hands-dark-large",
    "report-unavailable-light",
}

def main(directory):
    root = Path(directory)
    manifest = json.loads((root / "manifest.json").read_text())
    found = {}
    for test in manifest:
        for attachment in test.get("attachments", []):
            name = attachment.get("suggestedHumanReadableName", "")
            match = re.match(r"^pulse-batch2-(.+?)_", name)
            if not match or match.group(1) not in EXPECTED:
                continue
            key = match.group(1)
            assert key not in found, f"Duplicate screenshot: {key}"
            assert not attachment.get("isAssociatedWithFailure"), f"Failure attachment: {key}"
            source = root / attachment["exportedFileName"]
            assert source.parent == root and source.is_file(), f"Missing original: {key}"
            assert png_size(source) == (1206, 2622), f"Wrong simulator dimensions: {key}"
            target = root / ("pulse-batch2-" + key + ".png")
            shutil.copyfile(source, target)
            found[key] = source.name
    assert set(found) == EXPECTED, f"Missing screenshots: {sorted(EXPECTED - set(found))}"
    (root / "pulse-batch2-manifest.json").write_text(json.dumps(found, indent=2))
    print(f"OK: {len(found)} real pulse batch2 screenshots verified at 1206x2622")

if __name__ == "__main__":
    main(sys.argv[1])
