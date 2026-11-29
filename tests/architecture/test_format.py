from __future__ import annotations

from contextlib import redirect_stderr
import io
import os
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
from check_fortran_format import main  # noqa: E402


class FormatScopeTests(unittest.TestCase):
    def test_test_callers_share_source_procedure_catalogue(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "src").mkdir()
            (root / "tests/science").mkdir(parents=True)
            (root / "src/kernel.f90").write_text(
                "subroutine compute_test( &\n    & a, &\n    & b)\n"
                "    integer :: a\n    integer :: b\nend subroutine\n")
            caller = root / "tests/science/contracts.f90"
            previous = Path.cwd()
            try:
                os.chdir(root)
                for actuals, expected in (("1, 2", 1), (" &\n    & 1, &\n    & 2", 0)):
                    with self.subTest(actuals=actuals):
                        caller.write_text(f"call compute_test({actuals})\n")
                        errors = io.StringIO()
                        with patch.object(sys, "argv", ["check_fortran_format.py"]), \
                             patch("check_fortran_format.subprocess.run", return_value=SimpleNamespace(returncode=0)), \
                             redirect_stderr(errors):
                            self.assertEqual(expected, main())
                        if expected:
                            self.assertIn("contracts.f90:1: put one actual argument", errors.getvalue())
            finally:
                os.chdir(previous)


if __name__ == "__main__":
    unittest.main()
