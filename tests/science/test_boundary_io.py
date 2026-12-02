"""Exercise enabled and disabled boundary inputs through the real Fortran reader."""

from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


EXECUTABLE = Path(sys.argv.pop(1)).resolve()
VALID_SERIES = "2020 1 1 0 1\n2020 1 1 1 3\n2020 1 1 2 0\n"


class BoundaryInputContracts(unittest.TestCase):
    def run_reader(self, records=None, series=None, option="", expected_error=None):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "input"
            root.mkdir()
            if records is not None:
                (root / "boundaries.txt").write_text(records)
            if series is not None:
                (root / "boundary_series").mkdir()
                (root / "boundary_series" / "flow.txt").write_text(series)
            result = subprocess.run(
                [str(EXECUTABLE), "input", option],
                cwd=directory,
                capture_output=True,
                text=True,
                check=False,
            )
            output = result.stdout + result.stderr
            if expected_error is None:
                self.assertEqual(result.returncode, 0, output)
            else:
                self.assertNotEqual(result.returncode, 0, output)
                self.assertIn(expected_error, output)
            return output

    def test_disabled_reads_no_file(self):
        self.run_reader(option="disabled")

    def test_enabled_requires_file(self):
        self.run_reader(expected_error="Cannot open enabled boundary input")

    def test_empty_enabled_file(self):
        output = self.run_reader("# No active boundaries\n\n")
        self.assertIn("Loaded boundaries: 0", output)

    def test_constant_signed_zero_and_stage(self):
        for value in ("-2.5", "0", "+3e-2"):
            with self.subTest(value=value):
                output = self.run_reader(f"release 1 discharge constant {value}\nsea 2 stage constant -1\n")
                self.assertIn("Loaded boundaries: 2", output)

    def test_instantaneous_and_interval_mean(self):
        for mode in ("instantaneous", "interval_mean"):
            with self.subTest(mode=mode):
                self.run_reader(f"release 1 discharge {mode} flow\n", VALID_SERIES)
        self.run_reader("sea 2 stage instantaneous flow\n", VALID_SERIES)

    def test_minute_simulation_origin(self):
        series = VALID_SERIES + "2020 1 1 3 2\n"
        output = self.run_reader("release 1 discharge instantaneous flow\n", series, "minute_origin")
        self.assertIn("-1800.0", output)

    def test_invalid_boundary_records(self):
        cases = (
            ("a 1 discharge constant 1 extra", "Boundary records require"),
            ("a 1 discharge constant", "Boundary records require"),
            ("a 0 discharge constant 1", "outside the basin"),
            ("a 5 discharge constant 1", "outside the basin"),
            ("a 1.0 discharge constant 1", "Invalid boundary catchment"),
            ("a 1/ discharge constant 1", "Invalid boundary catchment"),
            ("a 3 discharge constant 1", "outside the active subbasins"),
            ("a 4 discharge constant -1", "must be nonnegative"),
            ("a 4 stage constant 1", "supports discharge boundaries only"),
            ("a 1 stage constant 1", "requires an external downstream outlet"),
            ("a 1 rating constant 1", "Unknown boundary condition"),
            ("a 1 discharge forecast flow", "Unknown boundary mode"),
            ("a 2 stage interval_mean flow", "does not accept interval_mean"),
            ("a 1 discharge constant NaN", "Nonfinite boundary constant"),
            ("a 1 discharge constant Inf", "Nonfinite boundary constant"),
            ("a 1 discharge constant missing", "Invalid boundary constant"),
            ("a 1 discharge constant 1/", "Invalid boundary constant"),
            ("a 1 discharge instantaneous ../flow", "Invalid boundary series identifier"),
            ("a" * 65 + " 1 discharge constant 1", "Invalid boundary identifier"),
            ("a 1 discharge constant 1\na 2 stage constant 2", "Duplicate boundary identifier"),
            ("a 2 discharge constant 1\nb 2 stage constant 2", "same outgoing connection"),
        )
        for record, message in cases:
            with self.subTest(record=record):
                self.run_reader(record + "\n", expected_error=message)

    def test_internal_target_requires_active_inertial_receiver(self):
        self.run_reader(
            "a 1 discharge constant 1\n",
            option="mixed_downstream",
            expected_error="requires the same downstream routing method",
        )
        self.run_reader(
            "a 1 discharge constant 1\n",
            option="inactive_downstream",
            expected_error="downstream catchment is outside the active subbasins",
        )

    def test_muskingum_accepts_shared_discharge_modes(self):
        self.run_reader("mc 4 discharge constant 0\n")
        for mode in ("instantaneous", "interval_mean"):
            self.run_reader(f"mc 4 discharge {mode} flow\n", VALID_SERIES)
            self.run_reader(f"mc 4 discharge {mode} flow\n", VALID_SERIES.replace("0 1\n", "0 -1\n"),
                            expected_error="must be nonnegative")

    def test_unsupported_method_rejected_by_routing_initialization(self):
        self.run_reader("a 4 discharge constant 1\n", option="unsupported_method",
                        expected_error="Unsupported boundary routing method")

    def test_series_file_required(self):
        self.run_reader("a 1 discharge instantaneous flow\n", expected_error="Cannot open time series")

    def test_strict_series(self):
        cases = (
            ("2020 1 1 0 0 1\n2020 1 1 2 0 2\n", "require year month day hour value"),
            ("2020 1 1 0 1 1\n2020 1 1 2 2 1\n", "require year month day hour value"),
            ("2020 1 1 0 NaN\n2020 1 1 2 2\n", "Nonfinite time series value"),
            ("2020 1 1 0 Inf\n2020 1 1 2 2\n", "Nonfinite time series value"),
            ("2020 1 1 0 1\n2020 1 1 0 2\n", "must increase strictly"),
            ("2020 1 1 2 1\n2020 1 1 0 2\n", "must increase strictly"),
            ("2020 2 30 0 1\n2020 3 1 0 2\n", "Invalid calendar date"),
            ("2020 1 1 24 1\n2020 1 2 0 2\n", "Invalid series timestamp"),
            ("2020 1 1 1 1\n2020 1 1 2 2\n", "does not cover all advanced model intervals"),
            ("2020 1 1 0 1\n2020 1 1 1 2\n", "does not cover all advanced model intervals"),
            ("2020 1 1 0 1\n", "at least two samples"),
        )
        for series, message in cases:
            with self.subTest(series=series):
                self.run_reader("a 1 discharge instantaneous flow\n", series, expected_error=message)


if __name__ == "__main__":
    unittest.main()
