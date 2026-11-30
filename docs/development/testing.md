# Testing and debugging

The regression suite covers both routing branches with the Magdalena fixture.
This page describes the test system and its reference commands. Change-specific
checks and pull-request expectations are maintained in
[CONTRIBUTING.md](https://github.com/hge-iph/mgb-core/blob/main/CONTRIBUTING.md).

## Test layout

The tracked case manifests and configurations are in
`tests/regression/magdalena_inertial/` and
`tests/regression/magdalena_muskingum/`. Both cases use the shared inputs from
the [Magdalena regression data v2 release](https://github.com/hge-iph/mgb-core/releases/tag/regression-data-v2).
The release contains the inputs and expected outputs; `fixtures.json` pins
its tag, asset name, archive SHA-256, per-file hashes, and baseline provenance.

`run_regression.py` stages and runs each case, `resolve_fixtures.py` verifies
release data, and `compare_regression.py` compares local output files. CTest
also runs the architecture check and regression-harness unit tests.
`model_settings` exercises optional defaults, nondefault settings, invalid
configuration values, restart precedence, canopy timestep scaling, configurable
subsurface drainage timescale, direct WC/Kinf inputs, and nondefault routing substeps using synthetic inputs
and compiled production routines with bounds checking.

The v2 parameter files supply final absolute resistance, WC, and Kinf values.
The model reads these inputs directly. Tests stage the released inputs with
the tracked configuration overrides and compare seven freshly generated
reference outputs using the existing tolerances.

## Release downloads and offline fixtures

Ordinary CTest runs download the pinned release automatically. This public
repository permits anonymous downloads. `MGB_GITHUB_TOKEN` or `GITHUB_TOKEN`
supplies optional authentication; redirect requests omit the token.

The download-only command verifies the complete fixture set:

```bash
python3 tests/regression/resolve_fixtures.py
```

The resolver stores the archive under
`~/.cache/mgb-model/regression/<sha256>/`. Each run verifies the archive,
extracts it into a temporary directory, and checks every file against the
tracked inventory. Cache integrity failures identify the archive to remove
before retrying. `--cache-dir` selects another cache directory.

An offline fixture directory contains `magdalena_inertial/input/`,
`magdalena_inertial/expected/`, and `magdalena_muskingum/expected/`, extracted
from the release archive. Its contents match the tracked inventory.
Configurations remain in Git and are applied during staging. The explicit offline directory takes precedence over the cache and
network:

```bash
python3 tests/regression/run_regression.py \
  --case-dir tests/regression/magdalena_inertial \
  --exe build/gfortran/mgb_model --fixtures-dir /path/to/fixtures
python3 tests/regression/run_regression.py \
  --case-dir tests/regression/magdalena_muskingum \
  --exe build/gfortran/mgb_model --fixtures-dir /path/to/fixtures
```

CMake exposes `MGB_REGRESSION_FIXTURES_DIR` for offline CTest runs and
`MGB_REGRESSION_CACHE_DIR` for an alternative archive cache. These options
apply to both routing cases in any compiler build tree:

```bash
cmake -S . -B build/gfortran -DMGB_REGRESSION_FIXTURES_DIR=/path/to/fixtures
ctest --test-dir build/gfortran --verbose --output-on-failure
```

Setting `MGB_REGRESSION_FIXTURES_DIR` to an empty value restores automatic
release resolution. Fixture integrity errors stop execution before the model
starts. Offline fixtures and results directories occupy separate directory
trees.

## Windows x64 with Intel ifx (validated)

The validated Windows Intel build uses `build/ifx` and the multi-configuration
executable under `build/ifx/Release`:

```powershell
ctest --test-dir build/ifx -C Release --verbose --output-on-failure -R regression_magdalena_
```

```powershell
python tests/regression/run_regression.py --case-dir tests/regression/magdalena_inertial --exe build/ifx/Release/mgb_model.exe --results-dir C:\mgbmagtest
```

## Linux x64 with Intel ifx (validated)

The validated Linux Intel build uses `build/ifx`:

```bash
ctest --test-dir build/ifx --verbose --output-on-failure -R regression_magdalena_
python tests/regression/run_regression.py --case-dir tests/regression/magdalena_inertial --exe build/ifx/mgb_model --results-dir /tmp/mgbmagtest
```

## Linux x64 with GNU Fortran 13.3 (validated)

The validated Linux GNU build uses `build/gfortran`:

```bash
ctest --test-dir build/gfortran --verbose --output-on-failure -R regression_magdalena_
python tests/regression/run_regression.py --case-dir tests/regression/magdalena_inertial --exe build/gfortran/mgb_model --results-dir /tmp/mgbmagtest
```

## Windows x64 with GNU Fortran (experimental, unvalidated)

The experimental MSYS2 UCRT64 workflow uses the single-configuration
executable in `build/gfortran`:

```bash
ctest --test-dir build/gfortran --verbose --output-on-failure -R regression_magdalena_
python tests/regression/run_regression.py --case-dir tests/regression/magdalena_inertial --exe build/gfortran/mgb_model.exe --results-dir /tmp/mgbmagtest
```

## Runtime staging behavior

For each run, the regression harness performs this sequence:

1. The harness creates a runtime directory and resolves verified release data.
2. It copies the shared fixture input directory to `<runtime>/input` and applies
   the tracked case configuration.
3. It creates `<runtime>/output`.
4. It runs the model with `cwd=<runtime>` and `MGB_NONINTERACTIVE=1`.
5. It compares selected outputs with the verified case references.

## Temporary output handling

`--results-dir` preserves staged inputs, outputs, and the HTML report for
inspection. Without that option, successful runs clean up their temporary
directory while failed runs preserve it and print its path.

## Output comparisons and tolerances

The compared outputs are:

- `discharge.bin`
- `level.bin`
- `total_water_storage.bin`
- `flooded_area.bin`

Each case manifest declares the inclusive simulation period. The runner reads
catchment count and timestep length from the effective `input/config.nml`,
including case-specific overrides. A binary output contains one
single-precision value per catchment per timestep. Flat zero-based index `i` maps to timestep
`i // catchment_count + 1` and catchment `i % catchment_count + 1`; the manifest
period determines the expected record count.

The comparator reports p99 and maximum absolute and relative error, both
maximum locations, and the number of values outside tolerance. The p99 uses
linear interpolation at sorted zero-based position `0.99 * (n - 1)`. Relative
error is `abs(actual - expected) / max(abs(expected), abs(actual), 1e-30)`. A
value passes when its absolute error is at most `atol` and its relative error
is at most `rtol`. Current manifests use `atol = 1.0` and `rtol = 0.1`.
These error statistics measure numerical drift; they do not establish whether
a changed hydrological trajectory is scientifically correct.

The inertial fixture requests two OpenMP threads, so regression builds execute
the existing parallel routing regions and verify the linked OpenMP runtime.
The `magdalena_muskingum` case selects routing mode 0 and compares discharge,
runoff, and total-water-storage records. It executes the Muskingum-Cunge
network path in every supported regression run.

## Source and architecture checks

The formatting checker, architecture policy checker, and focused architecture
tests run without a compiler:

```bash
python3 scripts/check_fortran_format.py
python3 scripts/check_fortran_architecture.py
python3 -m unittest discover -s tests/architecture
python3 -m unittest discover -s tests/regression
```

## Documentation checks

MkDocs builds the documentation in strict mode:

```bash
python3 -m mkdocs build --strict
```

The [Coding conventions](coding-conventions.md) guide describes the formatter
and its pinned dependency. The contribution guide combines these checks with
change-specific validation guidance.

## Compiler diagnostics

`ENABLE_FORTRAN_DIAGNOSTICS=ON` enables compiler warning output for cleanup
work. Apply the option to the compiler-named build tree being diagnosed.
Initialize oneAPI first when `ifx` is unavailable.

Linux Intel:

```bash
FC=ifx cmake -S . -B build/ifx -DCMAKE_BUILD_TYPE=Release -DENABLE_FORTRAN_DIAGNOSTICS=ON
cmake --build build/ifx
```

Windows Intel command prompt:

```cmd
set "FC=ifx"
cmake -S . -B build/ifx -DENABLE_FORTRAN_DIAGNOSTICS=ON
cmake --build build/ifx --config Release
```

GNU Fortran uses the same option with the `build/gfortran` configuration
command.

## Investigating regression failures

Pass `--results-dir` to keep staged inputs, outputs, and the report together.
The runner replaces its `input/`, `output/`, and `report.html` artifacts while
preserving unrelated files. Without that option, successful runs remove their
temporary directory while failed runs preserve it and print its path.

The regression harness uses `MGB_NONINTERACTIVE=1`, so console prompts do not
interrupt diagnostic runs. Inspect `model.log` and the preserved `output/`
directory in the runtime working directory. The
[Execution and data flow](../architecture/execution-and-data-flow.md) and
[I/O reference](../architecture/io-reference.md) identify the owners and
formats of runtime streams.

## Local HTML reports

Install the optional plotting dependency to create an offline interactive
report. Ordinary CTest and automatic regression CI use only the Python
standard library; the optional manual report workflow installs Plotly.

```bash
python -m pip install -r requirements-report.txt
python tests/regression/run_regression.py \
  --case-dir tests/regression/magdalena_inertial \
  --exe build/gfortran/mgb_model \
  --results-dir /tmp/mgb-regression-report \
  --threshold-abs 1e-2 \
  --threshold-rel 1e-3
```

The runner writes `output/` and `report.html` inside the results directory.
Each output includes catchments whose maximum absolute or relative error meets
either threshold. The report records both thresholds and selected IDs. It is
generated when comparisons finish, including tolerance failures, while model
startup or execution errors retain their ordinary runner message. Open the
report directly in a browser; its Plotly JavaScript is embedded in the file.

## Manual CI reports

The **Manual Regression Report** workflow becomes available in the repository's
Actions tab after its workflow file reaches the default branch. It runs only
through **Run workflow** (`workflow_dispatch`). Existing automatic regression
CI retains its normal triggers and acceptance checks.

A dispatch from workflow branch `main` with `target_ref` set to
`feature/river-extensions` builds and tests that branch. A same-repository branch,
tag, or commit SHA is accepted. The selected checkout supplies the scripts,
configuration, pinned report dependencies, fixture metadata, and model build.
The summary and artifact record its resolved SHA separately from the workflow
revision, so a branch moving later does not obscure the tested source.

The default case is `magdalena_muskingum`; `magdalena_inertial` selects the other
routing case. `threshold_abs` defaults to `0.1` and `threshold_rel` to `0.01`.
Both inputs are finite, non-negative chart-selection thresholds: a catchment
appears when either maximum error meets its threshold. The case manifest's
`atol` and `rtol` continue to determine regression acceptance.

The workflow uses Ubuntu 24.04, GNU Fortran 13, Python 3.12, and checksum-verified
release fixtures. Numerical mismatches fail the job while preserving the HTML
report generated after comparison. For example, the corrected Muskingum-Cunge
calculation on `feature/river-extensions` at `f5fcf53` (PR #28) intentionally
fails the existing discharge reference. A failed status therefore also applies
to a run that successfully produces a diagnostic report. Setup, build, model
startup, or model execution errors also fail the job and can leave no HTML.

The job summary links the run artifact and records the tested SHA, workflow
revision, thresholds, fixture release/hash, regression outcome, and report
availability. Run artifacts remain downloadable on failure for 14 days. After
downloading and extracting the artifact, `results/report.html` opens directly
in a browser with embedded Plotly. The artifact also retains staged inputs,
outputs, metadata, manifests, and available setup/build/run logs. The workflow
provides a downloadable report; it has no Pages deployment.

## Baseline versions

Release `regression-data-v2` records source commit
`771bc41989a360fbb91333e27b9881e0129b4d19`. Intel `ifx` 2026.2.0 on Debian 13
x64 produced all seven compared references using CMake 3.31.6, Release
optimization, OpenMP, and the tracked configurations. Output records remain
`float32`; parameter arrays use `real32` and model state uses `real64`.
Existing tolerances remain `atol = 1.0`, `rtol = 0.1`.

The release supplies the former effective resistance, WC, and Kinf values as
concrete input data. All other input bytes, 458 catchments, and 1,314 daily
records remain unchanged. Its expected directories contain only the seven
compared products. Release notes record parameter changes and numerical
differences against v1. The immutable `regression-data-v1` release remains
available for earlier source revisions.

Each baseline update receives a new release tag and archive. Earlier source
revisions retain their pinned release. Release preparation records the source
commit, exact compiler environment, unchanged or deliberately changed inputs,
and comparison statistics. The archive is verified locally before publication,
and both routing regressions use a fresh published download before fixture
files leave Git tracking. Baseline generation is an explicit maintenance step;
ordinary tests consume the pinned data.

## Scientific process contracts

The corrected river suite has 53 CTests. `process_contracts` covers soil, canopy,
ET energy sharing and resistance memory. Dedicated boundary, wind and connection
contracts cover strict inputs, exact series integrals, signed projections, activation,
CFL contributions and versioned ID-keyed connection restart. The companion
round-trips real64 geometry and discharge under whole-record reordering. Failure
cases cover missing/duplicate/unknown IDs, reversed orientation, changed endpoints,
mode and each numerical parameter, unsupported format, nonfinite values, list-directed
shortcuts, trailing fields and overlong physical records.

`river_extensions_contracts` checks the single inertial algorithm with no optional
inputs, low donor storage, zero wind, reversed donors, competing channel/lateral
withdrawals, no same-substep incoming credit, inactive domains and closed exchange.
The vertical-deficit rejection test diagnoses exhausted water before routing.
Combined sparse-wind, prescribed-discharge, external-stage and open/overbank tests
check requested, accepted and absolute unmet volumes across multiple substeps,
competing donor shortages in both directions, signed reversal, substep conservation
and continuation after actual connection-companion serialization. Negative-outlet
and dry-velocity cases retain coverage of issues #19 and #20.

`muskingum_boundary_contracts` checks constant, instantaneous and interval-mean
conditions, a knot inside an MC segment, additive confluences, zero and near-dry flow,
shortage diagnostics, oversized cold-start requests, split outer intervals and exact
requested/accepted volumes. Lower/upper admissible K bounds, X=0.5 and pulse/ramp
inputs retain nonnegative discharge and conservative component budgets. Natural
storage agrees with `sum(K*(X*Qin+(1-X)*Qout))`; two outer steps with evaporation
verify the stored loss-adjusted upstream endpoint.

Actual MC checkpoint write/read continuation preserves real64 component stores and
reach history for a zero-release donor and a natural receiving reach. Separate failure
cases cover missing companions, topology/reach/timestep mismatch, nonfinite fields,
list-directed slash/repetition/null shortcuts and trailing numeric fields.

`output_independence_contracts` advances two HRUs with a prescribed boundary and
checks identical physical/ET trajectories with repeated output packing. Prescribed
catchments continue land calculations. `river_extensions_runtime` exercises the actual
executable's combined inertial inputs and restart lifecycle, then MC zero release and
its required exact-state companion. Its MC runoff comparison verifies that a prescribed
outgoing connection leaves land calculations active.

```bash
ctest --test-dir build/gfortran --output-on-failure
ctest --test-dir build/ifx --output-on-failure
ctest --test-dir build/gfortran-issues --output-on-failure
```

GNU Release, Intel Release and GNU Debug with bounds checking and invalid/zero/overflow
traps complete both Magdalena simulations. The inertial regression passes. The corrected
MC discharge comparison against the pinned old numerical reference fails intentionally:
maximum absolute change is 56.685546875 m3/s and p99 is 16.053603515625 m3/s; 146444 values
exceed the unchanged strict absolute-or-relative tolerance. Runoff and terrestrial total
water storage remain exact. Reference data and tolerances remain unchanged; a replacement
reference requires explicit scientific review. There is no selectable old solver path.

Full land/ET interrupted-run equivalence remains outside these routing checks because
existing main restart omissions include ET memory and previous outer discharge.

### Local RS routing regression

The manual RS routing suite uses a locally supplied legacy dataset and a dedicated
`rs_routing_driver` executable. It preserves the full 8,649-catchment network and
runs seven feature cases with prescribed runoff and zero vertical exchange.
Production static/feature input adapters, accepted directional volumes and actual
hotstart files are exercised. Fresh-process continuation is checked at the original
clock origin and with reloaded series at a resumed origin. This covers routing
with prescribed exchange; land/ET and whole-model restart equivalence remain open.

The local conversion, run, expected-output and report commands are recorded in
[the implementation plan](https://github.com/hge-iph/mgb-core/blob/55ea40d777451658caf95f37f65129a0516d731d/.dev/plans/river-flux-rs-regression.md). Inputs,
results and expectations remain in ignored scratch/build paths. The suite has no
published fixture URL, pin change or scheduled regional CI job. Small synthetic
contracts remain in normal CTest coverage.
