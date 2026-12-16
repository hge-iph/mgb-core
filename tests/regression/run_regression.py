from __future__ import annotations

import argparse
from contextlib import ExitStack
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from compare_regression import RegressionFailure, case_shape, compare_manifest, load_manifest
from report_regression import ReportFailure, validate_thresholds, write_report
from resolve_fixtures import FixtureFailure, load_metadata, resolve_fixtures


class RunFailure(RuntimeError):
    pass


def prepare_results_dir(results_dir: Path | None) -> tuple[Path, bool]:
    if results_dir is None:
        return Path(tempfile.mkdtemp(prefix="mgb-regression-")), True

    results_dir.mkdir(parents=True, exist_ok=True)
    for name in ("input", "output", "hotstart", "restart", "report.html"):
        generated = results_dir / name
        if generated.is_symlink() or generated.is_file():
            generated.unlink()
        elif generated.is_dir():
            shutil.rmtree(generated)
    return results_dir, False


def stage_case(case_dir: Path, manifest: dict, results_dir: Path,
               fixture_root: Path | None = None) -> Path:
    input_dir = (fixture_root / manifest["fixtures"]["input_dir"] if fixture_root is not None
                 else case_dir / manifest["input_dir"])
    output_dir = results_dir / "output"
    shutil.copytree(input_dir, results_dir / "input")
    for relative_path in manifest.get("input_overrides", []):
        source = case_dir / relative_path
        shutil.copy2(source, results_dir / "input" / source.name)
    hotstart = (manifest.get("fixtures", {}) if fixture_root is not None else manifest).get("hotstart_dir")
    if hotstart is not None:
        source = (fixture_root if fixture_root is not None else case_dir) / hotstart
        shutil.copytree(source, results_dir / "hotstart")
    output_dir.mkdir(parents=True, exist_ok=True)
    return output_dir


def run_case(
    case_dir: Path,
    exe_path: Path,
    results_dir: Path | None = None,
    threshold_abs: float = 1.0e-2,
    threshold_rel: float = 1.0e-3,
    fixtures_dir: Path | None = None,
    cache_dir: Path | None = None,
) -> None:
    validate_thresholds(threshold_abs, threshold_rel)
    manifest_path = case_dir / "manifest.json"
    manifest = load_manifest(manifest_path)
    case_root = case_dir.resolve()
    if results_dir is not None:
        result_root = results_dir.resolve()
        if result_root == case_root or result_root in case_root.parents or case_root in result_root.parents:
            raise ValueError("results-dir must be outside the case directory and its parents")
        if fixtures_dir is not None:
            fixture_path = fixtures_dir.resolve()
            if (result_root == fixture_path or result_root in fixture_path.parents
                    or fixture_path in result_root.parents):
                raise ValueError("results-dir must not overlap the offline fixtures directory")
    runtime_root, temporary = prepare_results_dir(results_dir)
    keep_temp_dir = False
    fixture_context = ExitStack()

    try:
        fixture_root = None
        expected_dir = case_dir / manifest["expected_dir"]
        if "fixtures" in manifest:
            fixture_spec = manifest["fixtures"]
            metadata_path = case_dir / fixture_spec["metadata"]
            metadata = load_metadata(metadata_path)
            for entry in manifest["comparisons"]:
                name = f"{fixture_spec['expected_dir']}/{entry['path']}"
                if name not in metadata["files"]:
                    raise FixtureFailure(f"Missing fixture digest for compared output: {name}")
            fixture_root = fixture_context.enter_context(
                resolve_fixtures(metadata_path, fixtures_dir, cache_dir)
            )
            expected_dir = fixture_root / fixture_spec["expected_dir"]
        elif fixtures_dir is not None:
            raise FixtureFailure("This case has no release fixture metadata")
        output_dir = stage_case(case_dir, manifest, runtime_root, fixture_root)
        config_path = runtime_root / "input" / "config.nml"
        shape = case_shape(manifest, config_path)

        env = os.environ.copy()
        env["MGB_NONINTERACTIVE"] = "1"
        try:
            completed = subprocess.run(
                [str(exe_path.resolve())],
                cwd=runtime_root,
                env=env,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
            )
        except OSError as exc:
            raise RunFailure(f"Could not start model: {exc}") from exc
        if completed.returncode != 0:
            model_output = getattr(completed, "stdout", "")
            if model_output:
                print(model_output, file=sys.stderr, end="")
            raise RunFailure(f"Model exited with code {completed.returncode}")

        try:
            results = compare_manifest(
                manifest_path, expected_dir, output_dir, config_path
            )
            if "river_regression" in manifest:
                from river_regression import validate
                try:
                    validate(runtime_root, expected_dir, manifest, shape, results, exe_path)
                except RegressionFailure as exc:
                    exc.results = results
                    raise
        except RegressionFailure as exc:
            if results_dir is not None:
                try:
                    report_path = write_report(
                        results_dir, manifest, shape, exc.results, exc.errors, threshold_abs, threshold_rel
                    )
                    print(f"Regression report written to: {report_path}")
                except Exception as report_exc:
                    print(f"Could not write regression report: {report_exc}", file=sys.stderr)
            raise

        if results_dir is not None:
            try:
                report_path = write_report(
                    results_dir, manifest, shape, results, [], threshold_abs, threshold_rel
                )
            except Exception as exc:
                raise ReportFailure(f"Could not write regression report: {exc}") from exc
            print(f"Regression report written to: {report_path}")
    except (RunFailure, RegressionFailure, ReportFailure, OSError, ValueError) as exc:
        keep_temp_dir = results_dir is None
        print(str(exc), file=sys.stderr)
        if keep_temp_dir:
            print(f"Temporary work directory preserved at: {runtime_root}", file=sys.stderr)
        raise SystemExit(1) from exc
    finally:
        fixture_context.close()
        if temporary and not keep_temp_dir:
            shutil.rmtree(runtime_root)


def main() -> int:
    parser = argparse.ArgumentParser(description="Run an MGB regression case and compare selected outputs.")
    parser.add_argument("--case-dir", required=True, type=Path)
    parser.add_argument("--exe", required=True, type=Path)
    parser.add_argument("--results-dir", type=Path)
    parser.add_argument("--fixtures-dir", type=Path)
    parser.add_argument("--cache-dir", type=Path)
    parser.add_argument("--threshold-abs", type=float, default=0.1)
    parser.add_argument("--threshold-rel", type=float, default=0.01)
    args = parser.parse_args()

    try:
        run_case(
            args.case_dir.resolve(),
            args.exe.resolve(),
            args.results_dir.resolve() if args.results_dir else None,
            args.threshold_abs,
            args.threshold_rel,
            args.fixtures_dir.resolve() if args.fixtures_dir else None,
            args.cache_dir.resolve() if args.cache_dir else None,
        )
    except ValueError as exc:
        parser.error(str(exc))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
