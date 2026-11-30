"""Run the wind adapter against isolated valid and invalid input files."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


EXECUTABLE = str(Path(sys.argv.pop(1)).resolve())
PARAMETERS = "# Sparse parameters\n1 360 2e-5 shared\n3 180 4e-5 shared\n"
DIRECTIONS = "2020 1 1 0 360\n2020 1 1 1 180\n2020 1 1 2 90\n"


class WindInputContracts(unittest.TestCase):
    def run_input(self, parameters=PARAMETERS, directions=DIRECTIONS, valid=False):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            inputs = root / "input"
            (inputs / "wind_direction").mkdir(parents=True)
            (inputs / "wind_parameters.txt").write_text(parameters)
            (inputs / "wind_direction" / "shared.txt").write_text(directions)
            # Unreferenced malformed data must never be loaded.
            (inputs / "wind_direction" / "unused.txt").write_text("malformed\n")
            result = subprocess.run([EXECUTABLE, "io" if valid else "validate"], cwd=root, text=True, capture_output=True)
            if valid:
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            else:
                self.assertNotEqual(result.returncode, 0, "Invalid wind input was accepted")

    def test_sparse_shared_and_comment_records(self):
        self.run_input(valid=True)

    def test_optional_header(self):
        self.run_input("catchment river_azimuth_deg stress_coefficient direction_series\n" + PARAMETERS, valid=True)

    def test_invalid_parameters(self):
        for parameters in (
            PARAMETERS + "1 90 1e-5 shared\n",
            "0 0 2e-5 shared\n",
            "5 0 2e-5 shared\n",
            "1 -1 2e-5 shared\n",
            "1 361 2e-5 shared\n",
            "1 NaN 2e-5 shared\n",
            "1 0 NaN shared\n",
            "1 0 -2e-5 shared\n",
            "1 0 2e-5 shared extra\n",
            "1 0 2e-5 ../shared\n",
            "1 0 2e-5 missing\n",
            "1 0 2e-5/ shared\n",
        ):
            with self.subTest(parameters=parameters):
                self.run_input(parameters=parameters)

    def test_invalid_directions(self):
        for directions in (
            DIRECTIONS.replace("0 360", "0 -1"),
            DIRECTIONS.replace("0 360", "0 361"),
            DIRECTIONS.replace("0 360", "0 NaN"),
            DIRECTIONS.replace("0 360", "0 0 360"),
            DIRECTIONS.replace("0 360", "0 360 1"),
            DIRECTIONS.replace("1 180", "0 180"),
            DIRECTIONS.replace("1 180", "24 180"),
            DIRECTIONS.replace("2020 1 1 1", "2020 2 30 1"),
            DIRECTIONS.splitlines()[0] + "\n",
            "\n".join(DIRECTIONS.splitlines()[1:]) + "\n",
            "\n".join(DIRECTIONS.splitlines()[:2]) + "\n",
        ):
            with self.subTest(directions=directions):
                self.run_input(directions=directions)


if __name__ == "__main__":
    unittest.main()
