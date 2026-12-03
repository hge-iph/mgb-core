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
from check_fortran_format import check_layout, check_structural_layout, main  # noqa: E402


class AssociationLayoutTests(unittest.TestCase):
    def check(self, source: str) -> list[str]:
        return check_structural_layout(Path("kernel.f90"), source.splitlines(), set())

    def test_associations_preserve_array_sections_and_owner_groups(self) -> None:
        self.assertEqual([], self.check(
            "associate ( &\n"
            "    & a_catch => basin%area, & ! catchment area [km2]\n"
            "    & column => coefficients%table(:, 1)) ! coefficient column\n"
            "end associate\n"))

    def test_inline_and_packed_associations_are_rejected(self) -> None:
        for source in (
            "associate (area => basin%area)\n",
            "associate ( &\n    & area => basin%area, width => river%width)\n",
            "associate ( &\n    & area => basin%area, width => river%width, &\n    & depth => river%depth)\n",
        ):
            with self.subTest(source=source):
                self.assertTrue(any("one association" in error for error in self.check(source)))

    def test_long_equation_can_break_before_a_complete_factor(self) -> None:
        self.assertEqual([], self.check(
            "    next_storage(catchment_index) = previous_storage(catchment_index) &\n"
            "        & + lateral_discharge(catchment_index)*routing_timestep(catchment_index)\n"))

    def test_short_equation_stays_on_one_line(self) -> None:
        self.assertTrue(any("one physical line" in error for error in self.check(
            "    next_storage = previous_storage &\n        & + inflow\n")))

    def test_power_stays_with_its_base(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "kernel.f90"
            path.write_text("value = coefficient*(shape) &\n    & **exponent\n")
            self.assertTrue(any("powers with their base" in error for error in check_layout(path)))


class FormatScopeTests(unittest.TestCase):
    def test_formatter_parse_errors_fail_even_with_zero_exit_status(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "kernel.f90").write_text("module kernel\nend module\n")
            completed = SimpleNamespace(returncode=0, stdout="", stderr="ERROR: Bad continuation line format\n")
            errors = io.StringIO()
            with patch.object(sys, "argv", ["check_fortran_format.py", str(root)]), \
                 patch("check_fortran_format.subprocess.run", return_value=completed), \
                 redirect_stderr(errors):
                self.assertEqual(1, main())
            self.assertIn("ERROR: Bad continuation", errors.getvalue())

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
