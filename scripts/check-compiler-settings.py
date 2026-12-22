"""Check the compiler settings actually emitted for every first-party deployable contract."""

import json
from pathlib import Path
import subprocess


root = Path(__file__).resolve().parents[1]
config = json.loads(subprocess.check_output(["forge", "config", "--json"], cwd=root))
out = root / config["out"]
checked = 0
for source in sorted((root / "contracts").rglob("*.sol")):
    artifact = out / source.name / (source.stem + ".json")
    if not artifact.is_file():
        raise SystemExit(f"Missing build artifact for {source.name}")
    build = json.loads(artifact.read_text())
    if not build["bytecode"]["object"].removeprefix("0x"):
        continue
    metadata = build["metadata"]
    settings = metadata["settings"]
    optimizer = settings["optimizer"]
    details = optimizer.get("details", {})
    steps = details.get("yulDetails", {}).get("optimizerSteps", "")
    # Solidity omits the steps for its default sequence, which includes UnusedStoreEliminator.
    if (
        metadata["compiler"]["version"] != "0.9.0+commit.e1c1dafd"
        or settings["evmVersion"] != "osaka"
        or settings.get("viaIR", False)
        or optimizer["runs"] != 200
        or not details.get("yul")
        or not steps
        or "S" in steps
    ):
        raise SystemExit(f"Unexpected compiler or optimizer settings for {source.name}")
    checked += 1
if not checked:
    raise SystemExit("No deployable contracts found")
print(f"Verified compiler settings for {checked} contracts without the affected Yul step")
