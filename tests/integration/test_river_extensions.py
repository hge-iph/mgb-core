"""Exercise the actual executable's new inputs, diagnostics, and restart lifecycle."""

import argparse
import math
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tests/regression"))
from resolve_fixtures import resolve_fixtures  # noqa: E402


def set_key(config, key, value):
    config, count = re.subn(r"(?im)^(\s*" + re.escape(key) + r"\s*=)\s*[^!\n]*", r"\g<1> " + value + " ", config)
    if count != 1:
        raise AssertionError(f"Expected one {key} in fixture configuration")
    return config


def run_model(exe, work, expected_error=None):
    result = subprocess.run([str(exe)], cwd=work, env=dict(os.environ, MGB_NONINTERACTIVE="1"),
                            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60)
    output = result.stdout.decode("utf-8", errors="replace")
    if expected_error is None:
        if result.returncode != 0:
            raise AssertionError(output)
        assert "MGB MODEL ENDED SUCCESSFULLY" in output, output
    else:
        assert result.returncode != 0 and expected_error in output, output


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("exe", type=Path)
    parser.add_argument("--fixtures-dir", type=Path)
    parser.add_argument("--cache-dir", type=Path)
    args = parser.parse_args()
    exe = args.exe.resolve()
    with resolve_fixtures(ROOT / "tests/regression/fixtures.json", args.fixtures_dir, args.cache_dir) as fixtures:
        with tempfile.TemporaryDirectory(prefix="mgb-river-runtime-") as directory:
            work = Path(directory)
            source = fixtures / "magdalena_inertial/input"
            inputs = work / "input"
            shutil.copytree(source, inputs)
            shutil.copy2(ROOT / "tests/regression/magdalena_inertial/input/config.nml", inputs / "config.nml")
            (work / "output").mkdir()
            (work / "hotstart").mkdir()
            config = (inputs / "config.nml").read_text()
            config = set_key(config, "simulation_end", '"1979-01-02 00:00"')
            config = set_key(config, "hotstart_write_mode", "1")
            config = re.sub(r"(?im)^(&routing)\s*$", r"\1\n boundaries_enabled=1\n wind_stress_enabled=1\n lateral_connections_enabled=1", config)
            assert "boundaries_enabled=1" in config
            (inputs / "config.nml").write_text(config)
            rows = [line.split() for line in (inputs / "mini.gtp").read_text().splitlines()[1:] if line.strip()]
            count = len(rows)
            outlet = next(index for index, row in enumerate(rows, 1) if int(row[11]) < 0)
            upstream = next(index for index, row in enumerate(rows, 1) if int(row[11]) == outlet)
            bottom = struct.unpack(f"={count}i", (inputs / "flood_stage.bin").read_bytes())
            stage = float(bottom[outlet - 1])
            sill = max(bottom[upstream - 1] - float(rows[upstream - 1][15]),
                       bottom[outlet - 1] - float(rows[outlet - 1][15]))
            (inputs / "boundaries.txt").write_text(
                "# boundary_id catchment condition mode value_or_series\n"
                f"release {upstream} discharge interval_mean release\n"
                f"coast {outlet} stage instantaneous coast\n"
            )
            (inputs / "boundary_series").mkdir()
            (inputs / "wind_direction").mkdir()
            (inputs / "boundary_series/release.txt").write_text(
                "# year month day hour value\n" + "".join(f"1979 1 {day} 0 1.0\n" for day in range(1, 6))
            )
            (inputs / "boundary_series/coast.txt").write_text(
                "# year month day hour value\n" + "".join(f"1979 1 {day} 0 {stage}\n" for day in range(1, 6))
            )
            (inputs / "wind_direction/lagoon.txt").write_text(
                "# year month day hour direction_deg\n" + "".join(f"1979 1 {day} 0 270\n" for day in range(1, 6))
            )
            (inputs / "wind_parameters.txt").write_text(
                "# catchment river_azimuth_deg stress_coefficient direction_series\n"
                f"{upstream} 90 2e-5 lagoon\n{outlet} 90 2e-5 lagoon\n"
            )
            (inputs / "floodplain_connections.txt").write_text(
                "# connection_id from to mode width_m distance_m manning_n sill_elevation_m\n"
                f"lagoon_link {upstream} {outlet} open 3 1000 0.03 {sill}\n"
            )
            run_model(exe, work)
            for name in ("discharge.bin", "level.bin", "flooded_area.bin"):
                raw = (work / "output" / name).read_bytes()
                assert len(raw) == 2 * count * 4, (name, len(raw))
                assert all(math.isfinite(value) for (value,) in struct.iter_unpack("=f", raw)), name
            records = [line.split() for line in (work / "output/boundary_fluxes.txt").read_text().splitlines()
                       if line and not line.startswith("#")]
            assert len(records) == 4, records
            for record in records:
                values = list(map(float, record[2:]))
                assert len(values) == 3 and all(math.isfinite(value) for value in values), record
                assert values[2] >= 0, record
            release_records = [record for record in records if record[1] == "release"]
            assert all(abs(float(record[2]) - 86400) < 1.e-6 for record in release_records), release_records
            companion = work / "hotstart/connection_state_1979010300.txt"
            assert companion.is_file(), list((work / "hotstart").iterdir())
            state_records = [line.split() for line in companion.read_text().splitlines()
                             if line and not line.startswith("#")]
            assert state_records[0] == ["MGB_CONNECTION_STATE_V1"], state_records
            assert len(state_records) == 2 and len(state_records[1]) == 9, state_records
            assert state_records[1][:4] == ["lagoon_link", str(upstream), str(outlet), "1"], state_records
            assert list(map(float, state_records[1][4:8])) == [3.0, 1000.0, 0.03, sill], state_records
            assert math.isfinite(float(state_records[1][8])), state_records
            config = set_key(config, "simulation_start", '"1979-01-03 00:00"')
            config = set_key(config, "simulation_end", '"1979-01-03 00:00"')
            config = set_key(config, "hotstart_read_mode", "1")
            config = set_key(config, "hotstart_write_mode", "0")
            (inputs / "config.nml").write_text(config)
            backup = companion.with_suffix(".saved")
            companion.rename(backup)
            run_model(exe, work, "Missing lateral connection restart companion")
            backup.rename(companion)
            connections = inputs / "floodplain_connections.txt"
            valid_connections = connections.read_text()
            connections.write_text(valid_connections.replace("open 3 1000", "open 4 1000"))
            run_model(exe, work, "Connection restart geometry does not match configured connection")
            connections.write_text(valid_connections)
            run_model(exe, work)
            assert (work / "output/discharge.bin").stat().st_size == count * 4
            # Removed columns and Fortran list-directed shortcuts cannot silently change the schema.
            valid_series = (inputs / "boundary_series/release.txt").read_text()
            (inputs / "boundary_series/release.txt").write_text(valid_series.replace("1979 1 1 0 1.0", "1979 1 1 0 0 1.0"))
            run_model(exe, work, "Series records require year month day hour value")
            (inputs / "boundary_series/release.txt").write_text(valid_series.replace("1979 1 1 0 1.0", "1979 1 1 0 1.0/"))
            run_model(exe, work, "Invalid time series token")
            # The same boundary contract is evaluated by MC, including a required exact-state restart.
            (inputs / "boundary_series/release.txt").write_text(valid_series)
            config = set_key(config, "routing_mode", "0")
            config = set_key(config, "wind_stress_enabled", "0")
            config = set_key(config, "lateral_connections_enabled", "0")
            config = set_key(config, "simulation_start", '"1979-01-01 00:00"')
            config = set_key(config, "simulation_end", '"1979-01-01 00:00"')
            config = set_key(config, "hotstart_read_mode", "0")
            config = set_key(config, "hotstart_write_mode", "1")
            (inputs / "boundaries.txt").write_text(f"release {upstream} discharge constant 0\n")
            config = set_key(config, "write_runoff", "1")
            baseline_config = set_key(config, "boundaries_enabled", "0")
            (inputs / "config.nml").write_text(baseline_config)
            run_model(exe, work)
            natural_runoff = (work / "output/runoff.bin").read_bytes()
            (inputs / "config.nml").write_text(config)
            run_model(exe, work)
            assert (work / "output/runoff.bin").read_bytes() == natural_runoff, "MC boundary skipped land calculations"
            mc_companion = work / "hotstart/muskingum_state_1979010200.txt"
            assert mc_companion.read_text().startswith("MGB_MC_STATE_V1\n")
            config = set_key(config, "simulation_start", '"1979-01-02 00:00"')
            config = set_key(config, "simulation_end", '"1979-01-02 00:00"')
            config = set_key(config, "hotstart_read_mode", "1")
            config = set_key(config, "hotstart_write_mode", "0")
            (inputs / "config.nml").write_text(config)
            backup = mc_companion.with_suffix(".saved")
            mc_companion.rename(backup)
            run_model(exe, work, "Missing required Muskingum-Cunge restart companion")
            backup.rename(mc_companion)
            run_model(exe, work)
            records = [line.split() for line in (work / "output/boundary_fluxes.txt").read_text().splitlines()
                       if line and not line.startswith("#")]
            assert len(records) == 1 and all(float(value) == 0 for value in records[0][2:]), records
    print("River runtime inputs, boundary volumes, companion restart and strict series schema passed")


if __name__ == "__main__":
    main()
