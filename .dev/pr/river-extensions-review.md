> Historical review record: the controller and validation below describe the earlier PR revision. The current per-station, instantaneous implementation and full 2023–2024 comparison are recorded in [assimilation-simplification.md](assimilation-simplification.md).
>
> Tests have since been restored to the upstream cases with required compatibility changes. The branch-added feature tests, local RS verifier and conversion utility described below have been removed. The extensions use new input files and one first-version assimilation checkpoint schema. Two published RS-hydro regression cases now cover enabled features; the historical test inventory and commands below do not describe the current suite. See the [current PR description](description.md) and [fixture record](../plans/rs-hydro-regression.md).

# River extensions: architecture, delta review and validation

This historical review record concerns PR 28. Its comparison base is PR 26,
`refactor/modularity` at `23f1a395d2c2c97baab744d8af814a53dedfdffe`.
PR 26 continues to target `fix/explicit-model-settings`; PR 28 continues to
target `refactor/modularity`. Both remain separate PRs.

## Responsibility and interfaces

The river domain shares time-series kernels and discharge assimilation.
`local_inertial/` owns stage relaxation, downstream hydraulics, lateral
connections and wind. `muskingum_cunge/` owns its recurrence, network traversal
and conversion of accepted corrections into its inflow hydrograph. Their
existing routing entry points remain available; neither method imports the
other. The method-specific helpers have explicit `river_inertial_*` names.
The checker enforces the module paths and permitted dependencies.

The five flat variable modules remain the storage owners. Shared-variable
imports in the routing routines are scoped to their actual procedures.
No facade, forwarding layer, storage aggregate or new configuration setting
is introduced. `output_io` owns model output and both water ledgers.
`hotstart_io` owns binary state and both river companion formats. Input
readers own input records and use shared text parsing where needed.

The ownership revision is `f83d053`; residual cleanup is `6a402af`.
It removes the unconsumed general substitution reader and storage left after
prescriptions were replaced, and the constant-mode implementation that had no
supported input route. Constants still use equal interpolated endpoints.
Wind retains its internal interval sampling. The test fixtures now write
native boundary and assimilation inputs and explicit global response settings.

Public runtime contracts retain the approved behavior:

- Independent hydraulic and assimilation tables, flags, packed series and IDs.
- Instantaneous and interpolated inputs, with omitted rows/values or `NA`.
- Global response fraction 0.2 and observation count 3; site discharge Kp 4.
- Signed continuity corrections, accepted-water feedback and held gap memory.
- Separate physical-exchange and artificial-water ledgers, with unchanged
  filenames, headers, signs, units and record formatting.
- Existing binary payloads and versioned assimilation/connection companions,
  describe the formats used by that earlier branch revision.

The numerical equations are in the [assimilation](../../docs/model/river-assimilation.md),
[boundary](../../docs/model/river-boundaries.md),
[wind](../../docs/model/wind-stress.md) and
[connection](../../docs/model/lateral-connections.md) references.
The [component reference](../../docs/architecture/components-and-dependencies.md)
and [I/O reference](../../docs/architecture/io-reference.md) define ownership
and record layouts.

## What differs scientifically from upstream

The architecture preservation check uses frozen feature revision `7d57288`,
not upstream. It verifies that reorganizing accepted features preserves their
outputs. It does not establish equivalence of the new features to upstream or
to RS-legacy, nor does it establish observational accuracy for the defaults.

The following upstream differences are deliberate feature integration:

- The retired reservoir release/cap process is replaced by local assimilation.
  Observations change continuity water rather than directly replacing outgoing
  momentum or resetting a catchment to bankfull. Observation sites retain
  their land calculations. The retired configuration keys fail explicitly.
- Downstream stage supplies an external momentum head. Signed downstream
  discharge supplies an integrated flux request. Per-outlet slope/bankfull
  fallback replaces case-specific outlet routing rules.
- Lateral geometry is per connection, with open/overbank gating, accepted
  momentum and its own Courant bound. Competing explicit withdrawals use one
  donor-water acceptance factor. Inflow is credited by continuity at substep end.
- Wind adds its projected source using the existing meteorological speed.
  Its timing is fixed at outer-interval start. The inherited friction, dry-cell
  and main-channel Froude conventions remain in force.
- Muskingum-Cunge receives discharge corrections at both input endpoints.
  Assimilated reaches use their integrated corrected input/output hydrographs
  for component accounting. Their downstream contribution remains additive.
  Unobserved reaches retain upstream bookkeeping. Zero-flow fractions and
  velocity receive finite dry-case values; coefficient bounds and ordinary
  recurrence equations are retained.
- Available-water handling, observation qualification, requested/accepted/unmet
  accounting and companion restart memory support these new exchanges.
  Artificial water remains an explicit source or sink in the model balance.

The default outlet condition remains active independently of the new switch.
Muskingum-Cunge has network-derived reach inflow and local discharge
assimilation, but no external upstream hydrograph table or downstream
stage/discharge input. Only inertial outlets accept `boundaries.txt`. These
are implementation contracts, rather than a claim that specified inflow is
fundamentally incompatible with Muskingum-Cunge.

Explicit stage and bankfull conditions also introduce external depth into the
CFL calculation. The inherited unconfigured outlet uses local depth alone.
Adding `bankfull 0` can therefore change the substep sequence despite an
unchanged physical head. This enabled-feature numerical difference is separate
from preservation of the disabled default. The matched tests below establish
both facts; they do not establish improved accuracy from the changed substeps.

The PR does not introduce rating curves, decay, moving-average corrections,
observation-time shifting or forecast orchestration. Long gaps can accumulate
substantial artificial water. Stage relaxation can retain a flow-dependent
bias; station and model datum must be compatible.

## Matched comparison with upstream PR 26

On 2026-12-07, an unmodified archive of upstream
`23f1a395d2c2c97baab744d8af814a53dedfdffe` was built separately and compared
with feature `3a8163a9d7a07b6aee4e4faf41cb426d12f34fab`.
The documentation revision following this comparison changes no model source.
Both builds use GNU Fortran 13.3.0, CMake 4.2.3, Release flags and OpenMP on
Ubuntu 26.04.1 LTS x64. `OMP_DYNAMIC=FALSE` is common to every paired run.

Each routing case uses 458 catchments, 296 subbasins, nine HRUs and 1,314 daily
intervals labelled 1979-01-01 through 1982-08-06, with an 86,400-second model
timestep. Both start cold, with the same initial-state defaults and supplied
baseflow/geometry parameters. No hotstart is loaded or written. Precipitation
and all nine other non-configuration input files are byte-identical between
the two revisions. Meteorological optional series flags are zero, so the same
monthly climatology applies. Inertial uses two threads and Courant alpha 0.3;
Muskingum-Cunge uses the same default 24 routing substeps in each revision.
Both retain the reference-discharge defaults 0.333 and 0.7.

All common namelist assignments are equal. Upstream additionally has
`reservoir_substitution_enabled=0` and `reservoir_count=0`; the feature
configuration removes these retired keys. The four new extension switches
default to zero. This matches physical conditions while respecting the two
different input contracts. The same regression runner and pinned v2 fixture
inventory stage both executables.

| Routing case | Products compared | Paired result |
| --- | --- | --- |
| Inertial | Discharge, level, total water storage, flooded area | All four byte-identical; zero changed samples |
| Muskingum-Cunge | Discharge, total water storage, runoff | All three byte-identical; zero changed samples |

Each product contains 601,812 finite `float32` values. Across all seven files,
the maximum absolute difference and RMSE are zero. Both Muskingum-Cunge runs
pass the released references. Both inertial runs exceed the unchanged
reference tolerances at the same 230805 discharge, 1886 level, 157799 storage
and 53684 flooded-area samples. The inertial reference mismatch is inherited
from upstream; this branch does not introduce it in the matched scenario.

A second inertial pair changes the common global slope to 0.1 m/km. All four
products remain byte-identical across revisions. This covers the retained
positive-slope outlet path in addition to the ordinary zero-slope head.

### Explicit fallback and the same physical head

An additional feature run enables only `boundaries_enabled` and adds
`outlet_458 458 downstream bankfull 0`. Catchment 458 is the effective outlet.
The external head remains equal to the upstream zero-slope head, but the
configured boundary also contributes bankfull depth to the CFL calculation.
Relative to the unconfigured upstream run, the differences are:

| Product | Maximum absolute difference | RMSE |
| --- | --- | --- |
| Discharge, m³/s | 72.3892 | 1.37420 |
| Level, m | 0.0147324 | 0.000196447 |
| Total water storage, mm | 1.13330 | 0.00844375 |
| Flooded area, km² | 0.701911 | 0.00181946 |

The largest discharge difference occurs at catchment 303 in the first daily
interval (126.18255 versus 198.57170 m³/s), although the configured outlet is
458. The timestep is common to the active network, so the discretization
change affects interior cells as well as the outlet.

An isolated diagnostic archive of feature `3a8163a` disables only the added
bankfull-depth branch in `calculate_inertial_timestep`. With the same explicit
record, all four outputs then match upstream byte for byte. This isolates the
CFL extension as the cause; no solver change is applied to the working branch.
The result establishes numerical sensitivity, rather than the accuracy of
either timestep policy. Unifying those policies would be a separate scientific
change requiring timestep-convergence evidence.

A per-outlet slope of 0.1 m/km with the global slope left at zero agrees with
the upstream global 0.1 m/km path to input-rounding precision: maximum discharge
difference 0.0009765625 m³/s and maximum level difference 0.00000190735 m.
The inherited global reader converts a `real32` slope, while per-outlet fields
use `real64`. Equal decimal settings therefore need not have identical binary
values. The I/O and numerical references now state both this precision
distinction and the configured-head CFL rule.
A diagnostic using per-outlet decimal `0.10000000623986131` reproduces the
inherited global reader's converted binary slope exactly; all four products
then match the upstream positive-slope run byte for byte. This isolates input
precision as the cause of those small differences.

### Scope and historical assumptions

This comparison covers cold starts with reservoir substitution disabled,
rather than the retired reservoir release/storage-cap process or feature-on
agreement with RS-legacy. Restart and feature-on preservation against the
preceding feature revision remain separate checks below. Upstream logs report
zero general substitution gauges. Its unused general-substitution scalar and
allocated flags lack explicit initialization in that source revision; measured
GNU output equality is not a guarantee for arbitrary compiler or custom legacy
substitution setup. Current code removes that retired state.

Source inspection also finds an upstream reservoir-specific bounds risk:
preparation marks links `-2`, while the old discharge routine tests only
`i_down /= -1` before reading `river_length(i_down)`. A marked active link
can therefore index below the array's lower bound. The matched runs do not
enable that path, and no particular runtime outcome is inferred for it.
Current routing treats all negative indices as external links and retires
the reservoir-specific setup.

Scripts, the unmodified upstream snapshot/build, staged inputs, SHA-256 values,
per-file metrics, logs and the isolated CFL diagnostic are in ignored
`runs/upstream-behavior/`. No reference file, tolerance, CTest registration or
model source changes in this documentation revision.
Strict MkDocs build, 417 local documentation links/anchors, architecture,
Fortran layout and whitespace checks pass; the current model rebuild has no
source changes to compile.

## Validation of this architecture revision

Validation uses Ubuntu 26.04.1 LTS x64, GNU Fortran 13.3.0, CMake 4.2.3 and
Release OpenMP builds. The executable and source were frozen at `7d57288`
before editing. Object files and generated Fortran modules were cleaned and
rebuilt; the fresh executable matches the prior successful incremental build
byte for byte. Current-patch Intel/Windows checks remain pending.

- Both the ownership change and final cleanup reproduce 210 output, volume-ledger
  and restart files byte for byte across 19 regional scenarios. Cases include
  external stage, tidal import/export, discharge shortage, fallback, coincident
  outlet/observation sites, incomplete observation windows, resumed PI updates,
  restart without earlier observations, independent wind/connection switches
  and a cold run with all features enabled.
- Fresh paired Magdalena runs reproduce all seven disabled-feature binary
  output streams byte for byte against `7d57288`.
- Seven of eight unchanged CTest registrations pass, including Magdalena
  Muskingum. Magdalena inertial retains the known junction-width/reference
  mismatch: 230805 discharge, 1886 level, 157799 total-storage and 53684
  flooded-area values exceed the unchanged tolerances. This is the same
  signature as before the revision.
- Model-settings and input-migration checks pass. The native fixtures retain
  the prior numerical expectations while removing old-format translation.
- All 37 architecture/layout checker unit tests pass. Forbidden-import cases
  use independent fixtures and assert the specific consumer/dependency edge.
- Production architecture, Fortran layout, strict MkDocs and whitespace checks
  pass. No new CTest registration or revised fixture reference is introduced.

Commands for the maintained checks:

```bash
cmake --build build/gfortran -j 8
ctest --test-dir build/gfortran --output-on-failure
python -m unittest discover -s tests/architecture
python scripts/check_fortran_architecture.py
python scripts/check_fortran_format.py src tests/science
python -m mkdocs build --strict
python tests/regression/rs_inertial/verify.py build/gfortran/mgb_model /path/to/prepared-rs-bundle
```

The regional command requires NumPy and the prepared external input/hotstart
bundle. Its pinned six-hour comparison explicitly uses the earlier response
fraction 1, threshold 1 and Kp 0; separate cases cover the current defaults.
Feature-enabled regression from a clean checkout remains pending fixture
publication. Paired scripts, source/executable snapshots, logs and the 210-file
comparison manifests are disposable evidence in `runs/architecture-revision/`.
Those local artifacts are not a distributed regression dependency.

## Historical evidence and pending work

Superseded notes described different implementations, including removed flow
caps, per-site timescales, rolled-back MC reconciliation and earlier test
registrations. Their original text remains available in the
[pre-revision PR notes](https://github.com/hge-iph/mgb-core/tree/7d57288ea11ee4e85a414f5ba1f52558c8998639/.dev/pr)
and [plans](https://github.com/hge-iph/mgb-core/tree/7d57288ea11ee4e85a414f5ba1f52558c8998639/.dev/plans).
Upstream-owned release records are retained with historical labels. The
retired disposable release-preparation script is available in the
[upstream snapshot](https://github.com/hge-iph/mgb-core/blob/23f1a395d2c2c97baab744d8af814a53dedfdffe/.dev/pr/prepare-regression-release.py).
It is not a maintained release command for this branch.

RS fixture distribution and report curation remain later work in this PR.
Decay remains deferred. No reference release, report attachment, PR-base change
or upstream-PR merge accompanies this revision.

## Diff size and review boundary

The pre-revision comparison to the same upstream contained 89 paths, 6950
added lines and 1976 removed lines. The reviewed tree contains 77 paths.
Restoring procedure-scoped imports and retained symbol documentation reduces
routing churn against upstream. Consolidating superseded working notes removes
contradictory descriptions while retaining commit-addressed evidence. The
remaining generated SVG is the requested reproducible analytical illustration.

## Full delta disposition

The inventory below compares the final tree with upstream `23f1a39`.
Renames retain both old and new paths. Each entry explains its role in the
agreed feature scope or the cleanup; removed historical note files disappear
from the upstream delta because they were introduced only on this branch.
| Path | Disposition | Reason |
| --- | --- | --- |
| `.dev/pr/description.md` | Add | Current PR body; separates feature behavior, preservation evidence and pending work. |
| `.dev/pr/prepare-regression-release.py` | Retire | Retire disposable release code from .dev; historical source remains in upstream Git. |
| `.dev/pr/regression-data-v1.md` | Update | Label inherited release recipe as historical and link current evidence. |
| `.dev/pr/river-extensions-review.md` | Add | One current responsibility, behavior, validation and full-delta record. |
| `.dev/pr/validation.md` | Update | Label inherited validation recipe as historical and link current evidence. |
| `.gitignore` | Update | Ignore disposable runs while retaining the upstream scratch ignore. |
| `AGENTS.md` | Update | Record agreed architecture/regression focus, eight-test scope and investigation-file placement. |
| `CMakeLists.txt` | Update | Register feature kernels/readers and method paths; retire reservoir sources/test, preserve other registrations. |
| `README.md` | Update | Expose the supported river features through their current documentation. |
| `docs/architecture/architecture.md` | Update | Describe the active river domain and its existing flat storage owners. |
| `docs/architecture/components-and-dependencies.md` | Update | Document the method tree, exact import ownership and existing output/restart owners. |
| `docs/architecture/design-decisions.md` | Update | Explain explicit physical exchange versus artificial continuity corrections. |
| `docs/architecture/execution-and-data-flow.md` | Update | Retain upstream lifecycle detail while describing live forcing, correction and diagnostic timing. |
| `docs/architecture/io-reference.md` | Update | Reference native schemas, modes, controls, ledger signs and compatible restart formats. |
| `docs/assets/model/assimilation-relaxation.svg` | Add | Analytical relaxation figure requested for scientific documentation; generated independently of field runs. |
| `docs/development/build.md` | Update | Update the eight-test registration description after reservoir retirement; preserve supported build baselines. |
| `docs/development/continuous-integration.md` | Update | Update CI coverage from nine to eight tests after reservoir retirement; preserve platform guidance. |
| `docs/development/extending-processes.md` | Update | Preserve upstream extension examples; update live method paths, exchanges and existing test scope. |
| `docs/development/testing.md` | Update | Describe current registrations, inherited mismatch, matched-revision comparisons and local-only regional coverage. |
| `docs/migration/overview.md` | Update | Distinguish retained outlet fallback from retired reservoir/substitution geometry, topology and water accounting. |
| `docs/migration/routines-and-flow.md` | Update | Map legacy routines to actual method-owned implementations or explicit retirement. |
| `docs/migration/runtime-names.md` | Update | Map legacy names to the current input files and runtime variables. |
| `docs/migration/shared-variables.md` | Update | Keep legacy identifiers intact; map live flat variables and mark removed interfaces retired. |
| `docs/migration/source-files.md` | Update | Map old source files to current method directories and I/O ownership. |
| `docs/model/lateral-connections.md` | Add | Describe connection equations, donor acceptance, geometry and state continuity. |
| `docs/model/local-inertial-routing.md` | Update | Describe continuity corrections, outlet behavior and the configured-head versus inherited CFL depth rules. |
| `docs/model/model-processes.md` | Update | Describe live continuity, normal land calculations and independent river forcing. |
| `docs/model/muskingum-cunge-routing.md` | Update | Distinguish network-derived reach inflow, unsupported hydraulic inputs and local feedback entering the recurrence. |
| `docs/model/overview.md` | Update | Align the supported river capability overview with the active implementation. |
| `docs/model/parameters-and-initial-state.md` | Update | Describe inherited outlet cutoff, method support, per-outlet fallback and independent assimilation. |
| `docs/model/references.md` | Update | Primary sources supporting nudging, hydraulic routing and numerical water-accounting principles. |
| `docs/model/river-assimilation.md` | Add | Equations, timing, datum, gap memory, water budget and limitations without field-experiment narrative. |
| `docs/model/river-boundaries.md` | Add | External stage/flow equations, outlet eligibility, fallback, CFL distinction and signed exchange. |
| `docs/model/river-routing.md` | Update | Capability table separating network inflow, hydraulic conditions and assimilation in each method. |
| `docs/model/wind-stress.md` | Add | Specify projection, meteorological bearings, interval timing and inherited solver restrictions. |
| `mkdocs.yml` | Update | Expose the separate scientific river pages in navigation. |
| `scripts/check_fortran_architecture.py` | Update | Enforce method ownership paths, shared-module independence and permitted I/O imports. |
| `scripts/plot_assimilation_relaxation.py` | Add | Reproduce the documented analytical figure; optional documentation tooling. |
| `src/common/vars/attributes.f90` | Update | Retire old pseudo-2D face arrays; explicit connection geometry lives in parameters. |
| `src/common/vars/config.f90` | Update | Feature flags, modes and global assimilation controls; remove retired selectors and dead substitution fields. |
| `src/common/vars/forcing.f90` | Update | Independent observation/outlet/wind banks and maps; remove unconsumed substitution and constant banks. |
| `src/common/vars/parameters.f90` | Update | Explicit connection geometry and wind mappings replace retired reservoir/face configuration. |
| `src/common/vars/state.f90` | Update | Controller/window memory, accepted connection momentum and independent interval water ledgers. |
| `src/hydrology/catchment/catchment.f90` | Update | Keep land calculations active at observed sites instead of skipping substituted catchments. |
| `src/hydrology/river/assimilation.f90` | Add | Common observation qualification, discharge feedback and artificial-water accounting. |
| `src/hydrology/river/local_inertial/boundary_conditions.f90` | Add | Inertial-only external forcing evaluation and signed exchange accounting. |
| `src/hydrology/river/local_inertial/lateral_connections.f90` | Add | Inertial open/overbank kernels, accepted momentum and connection CFL bound. |
| `src/hydrology/river/local_inertial.f90` → `src/hydrology/river/local_inertial/routing.f90` | Move/update | Method ownership plus approved outlet, wind, face and storage-correction integration; scoped imports. |
| `src/hydrology/river/local_inertial/wind_stress.f90` | Add | Inertial-only directional stress kernel using existing meteorological speed. |
| `src/hydrology/river/muskingum_cunge.f90` → `src/hydrology/river/muskingum_cunge/routing.f90` | Move/update | Method ownership plus local discharge correction and corrected-hydrograph integration; scoped imports. |
| `src/hydrology/river/reservoir/operation.f90` | Retire | Retire the approved superseded reservoir release/cap route. |
| `src/hydrology/river/reservoir/prescribed_release.f90` | Retire | Retire the approved superseded exact prescription/cap equations. |
| `src/hydrology/river/series.f90` | Add | Shared pure sampling and integration used by observations, hydraulic forcing and wind. |
| `src/io/assimilation_io.f90` | Add | Load the independent native observation table, labelled Kp and series. |
| `src/io/boundary_io.f90` | Add | Load downstream-only conditions, per-outlet fallback and series. |
| `src/io/configuration_io.f90` | Update | Read and validate approved flags/global controls, observation time origin and retired-key migration errors. |
| `src/io/connection_io.f90` | Add | Read and validate explicit connection IDs, endpoints, mode and geometry. |
| `src/io/hotstart_io.f90` | Update | Keep binary layouts; own controller/connection companions, validation and matching. |
| `src/io/output_io.f90` | Update | Write both independent feature ledgers at their original pre-packing call positions. |
| `src/io/reservoir_io.f90` | Retire | Retire superseded reservoir-specific records after their approved replacement. |
| `src/io/series_io.f90` | Add | Shared strict timestamp, missing-value, identifier and text parsing for active river readers. |
| `src/io/static_input_io.f90` | Update | Retire old face/substitution readers; retain original soil/geometry input formats. |
| `src/io/wind_io.f90` | Add | Load sparse wind coefficients, reach bearing and shared direction series. |
| `src/simulation/main.f90` | Update | Remove retired allocations/log fields and call the live forcing allocator dimensions. |
| `src/simulation/runner.f90` | Update | Prepare enabled inputs, select routing, reset/write diagnostics and preserve physical step order. |
| `tests/architecture/test_architecture.py` | Update | Independent positive/negative path and dependency fixtures, including explicit forbidden-edge assertions. |
| `tests/model_settings/driver.f90` | Update | Exercise production parsers, controllers and restart through native current interfaces. |
| `tests/model_settings/test_model_settings.py` | Update | Check native schemas, explicit global controls, gaps, withdrawals, restart and unchanged existing settings. |
| `tests/regression/magdalena_inertial/input/config.nml` | Update | Remove retired reservoir activation/count keys; data, outputs, pin and tolerances remain unchanged. |
| `tests/regression/magdalena_muskingum/config.nml` | Update | Remove retired reservoir activation/count keys; data, outputs, pin and tolerances remain unchanged. |
| `tests/regression/rs_inertial/expected.json` | Add | Pinned six-hour regional reference with explicit original controller controls. |
| `tests/regression/rs_inertial/verify.py` | Add | Regional feature/restart verifier using a prepared local bundle; distribution remains pending. |
| `tests/science/output_independence_contracts.f90` | Update | Remove retired setup fields while preserving the existing repeated-packing trajectory check. |
| `tests/science/reservoir_contracts.f90` | Retire | Remove coverage for the approved retired reservoir method; live behavior is checked in existing suites. |
| `tests/science/river_coupling_contracts.f90` | Update | Use supported constant interpolated series to check live correction/storage/face balances; consolidate imports. |
