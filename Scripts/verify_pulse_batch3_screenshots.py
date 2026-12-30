#!/usr/bin/env python3
"""Strictly verify third-batch screenshots in addition to both earlier sets."""
import json
from pathlib import Path
import re
import shutil
import sys
from normalize_screenshots import png_size

EXPECTED = {"comparison-empty-light", "evidence-unavailable-light"}


def main(directory):
    root = Path(directory)
    found = {}
    for test in json.loads((root / "manifest.json").read_text()):
        for attachment in test.get("attachments", []):
            match = re.match(r"^pulse-batch3-(.+?)_", attachment.get("suggestedHumanReadableName", ""))
            if not match or match.group(1) not in EXPECTED:
                continue
            name = match.group(1)
            assert name not in found, "Duplicate: " + name
            assert not attachment.get("isAssociatedWithFailure"), "Failure attachment: " + name
            source = root / attachment["exportedFileName"]
            assert source.parent == root and source.is_file()
            assert png_size(source) == (1206, 2622), "Wrong dimensions: " + name
            shutil.copyfile(source, root / ("pulse-batch3-" + name + ".png"))
            found[name] = source.name
    assert set(found) == EXPECTED, "Missing: " + str(EXPECTED - set(found))
    (root / "pulse-batch3-manifest.json").write_text(json.dumps(found, indent=2))
    print("OK: 2 real pulse batch3 screenshots verified at 1206x2622")


if __name__ == "__main__":
    main(sys.argv[1])
