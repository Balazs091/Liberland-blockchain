"""Generate the compiler-compatible OpenZeppelin sources required by this project."""

import argparse
import hashlib
from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = ROOT / "lib/openzeppelin-contracts/contracts"
OUTPUT = ROOT / "lib/oz-solc-090/contracts"
EXPECTED_SHA256 = "d6a1bdb0cb9e347ea72ac0b0a5d8e784200aa47dde55ff71a997bb6c9a33474b"
PREFIX = "@openzeppelin/contracts/"
IMPORT = re.compile(r"""^import\s+(?:[^;'"]+?\s+from\s+)?['"]([^'"]+)['"]""", re.MULTILINE)
PRAGMA = re.compile(rb"^pragma solidity \^0\.8\.\d+;", re.MULTILINE)


def imports(source: Path) -> list[str]:
    return IMPORT.findall(source.read_text(encoding="utf-8"))


def sources() -> dict[Path, bytes]:
    """Follow direct and relative imports, preserving paths, license headers and implementation bytes."""
    pending = [
        UPSTREAM / name.removeprefix(PREFIX)
        for folder in ("contracts", "scripts", "test")
        for source in (ROOT / folder).rglob("*.sol")
        for name in imports(source)
        if name.startswith(PREFIX)
    ]
    outputs = {}
    while pending:
        source = pending.pop().resolve()
        name = source.relative_to(UPSTREAM.resolve())
        if name in outputs:
            continue
        outputs[name] = PRAGMA.sub(b"pragma solidity 0.9.0;", source.read_bytes())
        pending.extend(source.parent / dep for dep in imports(source))
    return outputs


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Reject missing, stale or edited outputs.")
    args = parser.parse_args()
    expected = sources()
    if not expected:
        raise SystemExit("No OpenZeppelin imports found.")
    unexpected = {path.relative_to(OUTPUT) for path in OUTPUT.rglob("*.sol")} - expected.keys()
    if unexpected:
        raise SystemExit(f"Unexpected generated sources in {OUTPUT}: {sorted(unexpected)}")
    digest = hashlib.sha256()
    for name, content in sorted(expected.items()):
        digest.update(name.as_posix().encode() + b"\0" + hashlib.sha256(content).digest())
    if digest.hexdigest() != EXPECTED_SHA256:
        raise SystemExit(f"Review changed OpenZeppelin sources before updating the pin: {digest.hexdigest()}")
    for name, content in expected.items():
        target = OUTPUT / name
        if target.is_file() and target.read_bytes() == content:
            continue
        if args.check:
            raise SystemExit(f"Regenerate missing or stale {target} with {Path(__file__).name}")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(content)
    print(f"OpenZeppelin compatibility sources: {len(expected)} files, SHA-256 {digest.hexdigest()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
