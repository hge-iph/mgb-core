# Testing and debugging

The regression suite covers both routing branches with Magdalena and RS-hydro fixtures.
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

`tests/regression/rs_hydro_inertial/` and `rs_hydro_muskingum/` contain the
RS configurations, station tables and manifests. Their shared inputs,
method-specific prepared states and references come from the
[RS-hydro regression data v1 release](https://github.com/hge-iph/mgb-core/releases/tag/regression-rs-hydro-v1),
pinned by `rs_hydro_fixtures.json`. These cases exercise enabled river
extensions and checkpoint replay over the complete regional network.

`run_regression.py` stages and runs each case, `resolve_fixtures.py` verifies
release data, and `compare_regression.py` compares local output files. CTest
also runs the architecture check and regression-harness unit tests.
`model_settings` exercises optional defaults, nondefault settings, invalid
configuration values, restart precedence, canopy timestep scaling, configurable
subsurface drainage timescale, direct WC/Kinf inputs, and nondefault routing substeps using synthetic inputs
and compiled production routines with bounds checking.
The tests retain the upstream cases, with compatibility changes for moved
modules and retired reservoir interfaces. The two RS cases add enabled
river-extension coverage through the existing regression harness.

The v2 parameter files supply final absolute resistance, WC, and Kinf values.
The model reads these inputs directly. Tests stage the released inputs with
the tracked configuration overrides and compare seven newly generated
case-specific products against the released references using the existing tolerances.

## Comparing source revisions

A published-reference check and a paired source-revision comparison answer
different questions. The first measures agreement with the pinned release;
the second measures the effect of a code change under matched conditions.
Both results remain visible when an inherited reference mismatch exists.

A paired comparison uses the same compiler, optimization, OpenMP settings,
fixture bytes, initial state and common configuration values for each routing
method. Retired zero-valued reservoir keys are removed only from the current
configuration; the upstream configuration retains its disabled values.
Extension switches are zero when checking ordinary routing. File hashes
establish byte equality, and numerical comparisons report finite values,
changed samples and maximum differences. Both runs can agree exactly while
failing the same older reference.

In the GNU Fortran 13.3 Release comparison of upstream PR #26 at `23f1a39`
and feature revision `3a8163a`, all seven Magdalena products are byte-identical
with extensions disabled. Muskingum-Cunge passes the published v2 reference;
both inertial executables show the same inherited mismatch after the
junction-width correction. The
[current PR validation record](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/.dev/pr/river-extensions-review.md#matched-comparison-with-upstream-pr-26)
records conditions and numerical results.

An explicit boundary record is an enabled-feature comparison. Even a
zero-offset bankfull record can change the
[CFL timestep](../model/river-boundaries.md#boundary-depth-and-numerical-timestep)
relative to the implicit default with the same head. A comparison therefore
records both the physical target and the discretization path. Boundary
exchange and assimilation corrections retain separate volume ledgers.

## Release downloads and offline fixtures

Ordinary CTest runs download the pinned release automatically. This public
repository permits anonymous downloads. `MGB_GITHUB_TOKEN` or `GITHUB_TOKEN`
supplies optional authentication; redirect requests omit the token.

The download-only command verifies the complete fixture set:

```bash
python3 tests/regression/resolve_fixtures.py
python3 tests/regression/resolve_fixtures.py --metadata tests/regression/rs_hydro_fixtures.json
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

CMake exposes `MGB_REGRESSION_FIXTURES_DIR` for offline Magdalena data and
`MGB_RS_REGRESSION_FIXTURES_DIR` for offline RS data. Each points to its own
verified extraction root: inventories reject extra files from another archive.
The RS root contains `rs_hydro/input/`, with each method's `hotstart/` and
`expected/` directories under `rs_hydro/inertial/` or `rs_hydro/muskingum/`.
`MGB_REGRESSION_CACHE_DIR` selects a common archive cache; separate SHA-256
subdirectories keep the two downloads independent. These options apply in
any compiler build tree:

```bash
cmake -S . -B build/gfortran \
  -DMGB_REGRESSION_FIXTURES_DIR=/path/to/magdalena-fixtures \
  -DMGB_RS_REGRESSION_FIXTURES_DIR=/path/to/rs-fixtures
ctest --test-dir build/gfortran --verbose --output-on-failure
```

An empty offline option restores automatic release resolution for that basin.
Fixture integrity errors stop execution before the model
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
   the tracked case configuration and listed input overrides.
3. It stages the optional prepared `hotstart/` directory and creates `<runtime>/output`.
4. It runs the model with `cwd=<runtime>` and `MGB_NONINTERACTIVE=1`.
5. It compares selected outputs with the verified case references.
6. RS cases validate ledgers, condition coverage and checkpoint replay.

## Temporary output handling

`--results-dir` preserves staged inputs, outputs, and the HTML report for
inspection. Without that option, successful runs clean up their temporary
directory while failed runs preserve it and print its path.

## Output comparisons and tolerances

The Magdalena manifests define seven case-specific output comparisons.
The [RS cases](#rs-hydro-regression-cases) add eight inertial and four Muskingum products.

| Case | Compared products |
| --- | --- |
| `magdalena_inertial` | `discharge.bin`, `level.bin`, `total_water_storage.bin`, `flooded_area.bin` |
| `magdalena_muskingum` | `discharge.bin`, `runoff.bin`, `total_water_storage.bin` |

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
report generated after comparison. The current inherited inertial reference
mismatch also produces a failed job with a diagnostic report; the matched
upstream comparison is documented above. A failed status therefore also applies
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

The three inherited scientific executables link the production model objects.
`process_contracts` covers soil, interception and ET behavior.
`river_coupling_contracts` checks current-step lateral inflow and the saved
outer-step discharge history through the production routing caller.
`output_independence_contracts` checks that repeated packing leaves physical
trajectories and diagnostics unchanged.

The model-settings tests retain raw-input and prepared-input checks, including
HRU redistribution, active-soil validation, settings bounds and restart precedence.

```bash
ctest --test-dir build/ifx --output-on-failure -R "process_contracts|river_coupling_contracts|output_independence_contracts"
```

CTest retains the eight registrations inherited from `refactor/modularity`,
with the retired reservoir test removed, and adds the two requested RS-hydro
regression cases. Test development focuses on architecture and regression
safety. Additional standalone feature suites remain outside this branch's
scope. Disposable feature investigations belong in `runs/`.

The Magdalena inertial v2 reference predates the inherited junction-width fix.
Its known tolerance failure is evaluated separately from paired same-compiler
comparisons. Fixture references and tolerances retain their pinned values.

## Extension validation

The [extension guide](extending-processes.md) connects each test boundary to
its implementation files. Method-level checks pass explicit numerical
arguments to equation procedures. Configuration checks use the production
namelist reader and process selection, so they expose IDs rejected before
dispatch. Coupling checks exercise the actual caller, current lateral inflow
and saved discharge history.

A new method receives checks selecting that method within the existing test
registrations. The two default Magdalena configurations exercise the existing
selections, with optional river extensions and hotstarts disabled. They do
not establish enabled-feature or uninterrupted/restarted equivalence. The
RS-hydro fixture supplies regional enabled-feature and short checkpoint-replay coverage.

A refactor comparison can retain paired outputs from the same inputs, compiler
and build configuration before and after a change. The pinned reference
comparison and the paired comparison answer different questions. The upstream
[PR validation record](https://github.com/hge-iph/mgb-core/blob/refactor/modularity/.dev/pr/modularity-validation.md)
records the inherited junction-width mismatch and its paired-output evidence.
An extension records its own numerical effects and intentionally revised
scientific behavior.

## RS-hydro regression cases

Both cases advance all 8,649 catchments for 168 hourly intervals, from
15 May 2024 00:00 through 21 May 23:00, closing at 22 May 00:00. Separate
one-day, core-generated prepared states retain each routing method's land
and river initialization. CI stages these states directly. Warmup, reference
generation and input preparation run offline.

The 29 inertial and 26 Muskingum station rows exercise natural-flow and plant
discharges, immediate first readings, a valid zero, shared observations with
independent factors, headwater and confluence updates, an isolated reading
and an entirely missing cold series. Inertial additionally assimilates three
level series. The observation schedule includes a full-day gap, six-hourly
returns, regular recovery and a final 72-hour cutoff. Missing observations
retain the inferred correction. Realized physical forcing continues through
the cutoff; this is a conditional hindcast rather than a weather forecast.

The inertial case includes stage and signed-discharge boundaries, bankfull
and slope fallbacks, the ordinary unconfigured outlet, binary wind speed with
sparse/shared directions, and 1,032 open/overbank connections. CI uses the
ordinary production executable and frozen reference values.

The model runs all 8,649 catchments. Every output value is checked for
finiteness and every stream for its full record count. Numeric references
retain all 168 hours at 72 selected catchments: every assimilation site,
configured outlet, the ordinary outlet, representative wind and connection
locations, downstream reaches and confluence inputs. Eight fields are
compared for inertial and four for Muskingum. The case manifest's
`reference_catchments` lists the one-based model IDs in stored column order.
Each compact reference uses the same little-endian REAL32, time-major layout
as model output, with those selected columns. Cases without that field retain
whole-network reference comparisons. Failure locations and report charts use
the original model IDs.

The binary comparator requires both absolute and
relative limits. Fixed absolute limits are 0.01 m3/s for discharge, 0.001 m
for levels, 0.001 mm for runoff/soil/surface storage, 0.01 mm for total water
storage, and 0.0001 km2 for flooded area; all relative limits are 0.001.
The total-storage bound accounts for REAL32 output/checkpoint quantization:
at about 22,911 mm, one output ULP is 0.001953125 mm. References and bounds
remain fixed across runs.

Ledger reference and replay differences have a fixed interval-average bound
of 0.01 m3/s, equivalent to 36 m3 per hourly record. Accounting identities
use separate 1e-6 m3 absolute or 1e-11 relative roundoff limits. Analytically
prescribed discharge integrals use tighter dedicated checks. Controller and
connection reference rates use an absolute 0.01 m3/s bound. Coverage checks
also require both signs, withdrawal limitation, immediate returning updates,
held gap corrections, dry-sill closure and conservative pair transfers.

Each case runs a 26-hour prefix and resumes its checkpoint for 24 hours,
crossing the first returning observation. Binary precipitation and wind
forcing are sliced at the restart offset; text series retain calendar dates.
Replayed fields and ledgers are compared with the continuous trajectory.
The REAL32 land checkpoint and inherited Muskingum source-component state
limit the scope of restart equivalence; the case establishes the stated
gap/recovery contract within its fixed bounds.

```bash
ctest --test-dir build/gfortran --output-on-failure -R regression_rs_hydro_
```

The published source baseline is `7a59c607dc10b87c8ffc8bec730106d054624924`.
Linux GNU Fortran 13.3 and Intel ifx 2026.2 pass both RS cases. Current-patch
Windows validation remains pending. The inherited Magdalena inertial
reference mismatch remains visible and its references and tolerances are
unchanged. The [fixture design record](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/.dev/plans/rs-hydro-regression.md)
records preparation, scope and limitations. The release contains shared model
inputs, prepared states, compact numeric references and a short provenance
record. The archive occupies approximately 8.8 MB compressed.
