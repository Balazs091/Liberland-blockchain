"""Protect the reviewed dependency inputs and the compiler-only transformation."""

import importlib.util
import re
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
from unittest.mock import patch

SPEC = importlib.util.spec_from_file_location("prepare", Path(__file__).with_name("prepare-solidity-deps.py"))
PREPARE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PREPARE)


class DependencyPreparationTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        output = patch.object(PREPARE, "OUTPUT", Path(directory.name))
        output.start()
        self.addCleanup(output.stop)

    def prepare(self, *args):
        with patch.object(sys, "argv", ["prepare-solidity-deps.py", *args]), redirect_stdout(StringIO()):
            self.assertEqual(PREPARE.main(), 0)

    def test_only_reviewed_pragmas_change(self):
        self.prepare()
        self.prepare("--check")
        files = list(PREPARE.OUTPUT.rglob("*.sol"))
        self.assertEqual(len(files), 36)
        changed = 0
        for generated in files:
            original = (PREPARE.UPSTREAM / generated.relative_to(PREPARE.OUTPUT)).read_bytes()
            updated = generated.read_bytes()
            if updated != original:
                changed += 1
                self.assertEqual(re.sub(rb"(?m)^pragma solidity \^0\.8\.\d+;", b"pragma solidity 0.9.0;", original), updated)
        self.assertEqual(changed, 25)

    def test_check_rejects_missing_edited_or_unexpected_sources(self):
        with self.assertRaisesRegex(SystemExit, "Regenerate"):
            self.prepare("--check")
        self.prepare()
        existing = next(PREPARE.OUTPUT.rglob("*.sol"))
        existing.write_bytes(b"edited")
        with self.assertRaisesRegex(SystemExit, "Regenerate"):
            self.prepare("--check")
        self.assertEqual(existing.read_bytes(), b"edited")
        self.prepare()
        (PREPARE.OUTPUT / "Unexpected.sol").touch()
        with self.assertRaisesRegex(SystemExit, "Unexpected"):
            self.prepare()

    def test_unreviewed_input_fails_before_writing(self):
        with patch.object(PREPARE, "sources", return_value={Path("Extra.sol"): b"contract Extra {}"}):
            with self.assertRaisesRegex(SystemExit, "Review changed"):
                self.prepare()
        self.assertEqual(list(PREPARE.OUTPUT.iterdir()), [])


if __name__ == "__main__":
    unittest.main()
