"""Run Slither unsuppressed and require reviewed counts and normalized finding identities."""

from __future__ import annotations

import collections
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path


# See docs/Static-Analysis.md for the detector list and its assumptions.
EXPECTED_COUNTS = {
    "High": 4,
    "Medium": 89,
    "Low": 361,
    "Informational": 193,
    "Optimization": 0,
}


def slither_command() -> list[str]:
    """Use one explicit interpreter when a virtual-environment entrypoint has a stale installation path."""
    interpreter = os.environ.get("SLITHER_PYTHON")
    return [interpreter, "-m", "slither"] if interpreter else ["slither"]


def finding_fingerprints(detectors: list[dict]) -> dict[str, int]:
    """Fingerprint finding content, ignoring source-line shifts and whitespace, but retaining multiplicity."""
    fingerprints = collections.Counter()
    for detector in detectors:
        description = re.sub(r"#\d+(?:-\d+)?", "#", detector["description"])
        description = " ".join(description.split())
        identity = [detector["check"], detector["impact"], detector["confidence"], description]
        encoded = json.dumps(identity, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        fingerprints[hashlib.sha256(encoded).hexdigest()] += 1
    return dict(sorted(fingerprints.items()))


def main() -> int:
    """Reject both severity-count drift and different findings that happen to retain the same counts."""
    with tempfile.TemporaryDirectory(prefix="liberland-slither-") as temporary_directory:
        report_path = Path(temporary_directory) / "report.json"
        completed = subprocess.run(
            [*slither_command(), ".", "--json", str(report_path), "--fail-none"],
            check=False,
        )
        if completed.returncode != 0:
            print(f"Slither execution failed with exit code {completed.returncode}.", file=sys.stderr)
            return completed.returncode

        with report_path.open(encoding="utf-8") as report_file:
            report = json.load(report_file)

    detectors = report.get("results", {}).get("detectors", [])
    counted_impacts = collections.Counter(detector.get("impact", "Unknown") for detector in detectors)
    actual_counts = {impact: counted_impacts.get(impact, 0) for impact in EXPECTED_COUNTS}
    unexpected_counts = {
        impact: count for impact, count in counted_impacts.items() if impact not in EXPECTED_COUNTS
    }
    if actual_counts != EXPECTED_COUNTS or unexpected_counts:
        print("Slither finding counts changed; inspect the reports and update the documentation.", file=sys.stderr)
        print(f"Expected: {EXPECTED_COUNTS}", file=sys.stderr)
        print(f"Actual:   {actual_counts}", file=sys.stderr)
        if unexpected_counts:
            print(f"Unexpected impacts: {unexpected_counts}", file=sys.stderr)
        return 1

    baseline_path = Path(__file__).with_name("slither-baseline.json")
    with baseline_path.open(encoding="utf-8") as baseline_file:
        baseline = json.load(baseline_file)
    actual_fingerprints = finding_fingerprints(detectors)
    if baseline.get("schemaVersion") != 1 or actual_fingerprints != baseline.get("findings"):
        print(
            "Slither finding identities changed; inspect the full report before updating the baseline.",
            file=sys.stderr,
        )
        expected = collections.Counter(baseline.get("findings", {}))
        actual = collections.Counter(actual_fingerprints)
        print(f"Added/changed: {dict(actual - expected)}", file=sys.stderr)
        print(f"Removed/changed: {dict(expected - actual)}", file=sys.stderr)
        return 1

    print(f"Slither baseline verified: {len(detectors)} unsuppressed findings {actual_counts}; identities match")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
