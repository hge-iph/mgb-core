# River extensions: architecture, delta review and validation

This is the current review record for PR 28. Its comparison base is PR 26,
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
  including earlier assimilation companions, remain compatible.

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

The PR does not introduce rating curves, decay, moving-average corrections,
observation-time shifting or forecast orchestration. Long gaps can accumulate
substantial artificial water. Stage relaxation can retain a flow-dependent
bias; station and model datum must be compatible.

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
| `docs/development/testing.md` | Update | Describe current eight registrations, known fixture mismatch and local-only regional coverage. |
| `docs/migration/overview.md` | Update | Explain approved reservoir/substitution retirement and current local assimilation inputs. |
| `docs/migration/routines-and-flow.md` | Update | Map legacy routines to actual method-owned implementations or explicit retirement. |
| `docs/migration/runtime-names.md` | Update | Map legacy names and document the approved mixed-file migration. |
| `docs/migration/shared-variables.md` | Update | Keep legacy identifiers intact; map live flat variables and mark removed interfaces retired. |
| `docs/migration/source-files.md` | Update | Map old source files to current method directories and I/O ownership. |
| `docs/model/lateral-connections.md` | Add | Describe connection equations, donor acceptance, geometry and state continuity. |
| `docs/model/local-inertial-routing.md` | Update | Describe accepted lateral exchange, estimated correction volumes and configurable outlet behavior. |
| `docs/model/model-processes.md` | Update | Describe live continuity, normal land calculations and independent river forcing. |
| `docs/model/muskingum-cunge-routing.md` | Update | Describe the local discharge correction entering the existing recurrence. |
| `docs/model/overview.md` | Update | Align the supported river capability overview with the active implementation. |
| `docs/model/parameters-and-initial-state.md` | Update | Describe configurable outlet fallback and independent observation assimilation. |
| `docs/model/references.md` | Update | Primary sources supporting nudging, hydraulic routing and numerical water-accounting principles. |
| `docs/model/river-assimilation.md` | Add | Equations, timing, datum, gap memory, water budget and limitations without field-experiment narrative. |
| `docs/model/river-boundaries.md` | Add | External stage/flow equations, configurable fallback and signed boundary exchange. |
| `docs/model/river-routing.md` | Update | Connect both routing methods to their shared and method-specific river capabilities. |
| `docs/model/wind-stress.md` | Add | Specify projection, meteorological bearings, interval timing and inherited solver restrictions. |
| `mkdocs.yml` | Update | Expose the separate scientific river pages in navigation. |
| `scripts/check_fortran_architecture.py` | Update | Enforce method ownership paths, shared-module independence and permitted I/O imports. |
| `scripts/migrate_river_inputs.py` | Add | Approved one-shot mixed-input migration with preview, backups and explicit timescale conflict handling. |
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
| `tests/regression/test_river_input_migration.py` | Add | Preview, backup, shared-series, namelist-comment and heterogeneous-timescale migration checks. |
| `tests/science/output_independence_contracts.f90` | Update | Remove retired setup fields while preserving the existing repeated-packing trajectory check. |
| `tests/science/reservoir_contracts.f90` | Retire | Remove coverage for the approved retired reservoir method; live behavior is checked in existing suites. |
| `tests/science/river_coupling_contracts.f90` | Update | Use supported constant interpolated series to check live correction/storage/face balances; consolidate imports. |
