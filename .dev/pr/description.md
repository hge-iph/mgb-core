Ports RS downstream forcing, wind and floodplain exchange into the modular core. Local observations adjust signed lateral water through continuity, with explicit accounting of additions and withdrawals. Downstream stage/discharge conditions control the external boundary; interior observations infer signed artificial lateral flow through continuity while the river momentum equation keeps its physical role.

This is a substantial extension of the RS functionality: reusable time series replace case-specific switches, hydraulic boundaries and assimilation have independent ownership, artificial water is accounted explicitly, and observation gaps and restarts preserve controller state. These improvements concern model behavior, numerical accounting and usability; observational skill still depends on geometry, datum, forcing and gain selection.

Closes #19. Closes #20. Stacked on #26: this PR targets `refactor/modularity`; #26 separately targets `fix/explicit-model-settings`.

## Implemented behavior

- **Downstream hydraulics:** inertial outlets accept stage or signed discharge time series, including constant targets and varying external stages. The inherited global slope/bankfull condition remains active with the extension disabled. Missing instantaneous forcing uses the configured bankfull-offset or surface-slope fallback. A constant external stage supplies a hydraulic head; the simulated outlet-cell stage responds to the resulting gradient. Muskingum-Cunge retains network-derived reach inflow and has no downstream hydraulic input.
- **Local observation assimilation:** both routing methods use incremental PI discharge feedback; inertial routing also maps observed level to storage and applies implicit storage relaxation. Both enter continuity as signed lateral water, with available-water withdrawal handling, accepted-flow feedback during updates, and separate requested/accepted/unmet water accounting. No upstream state replacement or graph traversal is introduced.
- **Missing observations:** instantaneous mode uses only samples at the current outer timestep. A configurable consecutive-sample gate qualifies new updates; incomplete windows hold the previous correction and PI residual. Interpolated mode bridges missing samples and integrates discharge targets over hydraulic substeps. Forecast cutoffs require causal instantaneous inputs. The window is an availability check, not a moving average.
- **Wind and floodplain connections:** directional wind stress uses existing meteorological speed and sparse/shared direction series. Explicit open/overbank connections support signed transfers, sill geometry, accepted momentum and connection timestep constraints. Wind and lateral exchange are independently enabled. Competing channel/connection withdrawals share donor-water acceptance.
- **Restarts and architecture:** binary state layouts are preserved. Versioned companions retain assimilation flow, PI history, observation count/timestamp and lateral connection state. Earlier assimilation companions remain readable. Routing methods have separate directories and own their numerical integration and storage adapters. Shared modules contain time-series kernels and discharge assimilation; stage relaxation, boundaries, wind and lateral exchange belong to the inertial method. Model output and restart serialization remain in the existing I/O owners; mutable storage stays in the five flat variable modules.

[Assimilation equations, rationale and limitations](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/river-assimilation.md) · [Hydraulic boundary equations and fallback](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/river-boundaries.md) · [Wind](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/wind-stress.md) · [Lateral connections](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/lateral-connections.md)

## Inputs and accounting

`boundaries_enabled` controls `boundaries.txt` and `boundary_series/`. `assimilation_enabled` independently controls `assimilation.txt` and `assimilation_series/`. Each defaults to zero. A downstream outlet can also host an assimilation site; identifiers are unique within each role.

The assimilation response is configured globally as `tau = assimilation_timescale_fraction * model_timestep` (default fraction 0.2). The global consecutive-observation count defaults to 3. Per-site discharge `kp` is optional, labelled in the header and defaults to 4; zero selects integral feedback. There is no per-site timescale override.

`boundary_fluxes.txt` reports physical boundary exchange, positive for export. `assimilation_fluxes.txt` reports artificial water, positive for addition. Both record interval requested, accepted and signed unmet volumes, together with gross volumes in each direction.

The mixed boundary format is retired. The [migration tool](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/scripts/migrate_river_inputs.py) previews the split and writes only with `--apply`, preserving backups. Uniform effective site timescales become one global fraction; heterogeneous timescales require an explicit global choice and list affected sites. [I/O reference](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/architecture/io-reference.md).

The [migration reference](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/migration/overview.md#river-boundary-and-substitution-migration) distinguishes the retained outlet default from retired reservoir release replacement, storage caps and geometry/topology changes. Local feedback is a deliberate scientific replacement; it does not reproduce exact substitutions.

## Validation

Current checks use Linux x64, GNU Fortran 13.3, CMake Release:

- Matched runs against unmodified upstream PR #26 (`23f1a39`) reproduce all seven Magdalena output streams byte for byte with extensions disabled: 458 catchments, 1,314 daily records, identical forcing and cold-start conditions, GNU Fortran 13.3 Release. A positive-global-slope inertial pair is also byte-identical. Both revisions pass the Muskingum reference and show the same inherited inertial reference mismatch; references and tolerances are unchanged.
- Build, architecture, Fortran layout and strict MkDocs checks pass. The eight inherited CTest registrations are unchanged; seven pass. All seven disabled-feature Magdalena streams also match frozen pre-revision `7d57288`, independently verifying preservation through the architecture revision.
- Model-settings checks cover controller response, missing values, observation windows, independent inputs, withdrawals and restart compatibility. Migration checks cover preview, backups, shared series, timescale conflicts and failed preflight without partial writes.
- The standalone regional RS verifier passes for stage/discharge/fallback, signed exchange, wind, lateral transfers and restarted assimilation gaps. Against frozen `7d57288`, 210 output, ledger and restart files are byte-identical across nineteen regional scenarios, including cold starts and independently enabled wind/connections. This verifies preservation through the architecture revision; the upstream feature changes are justified separately in the review record.

The build was repeated after cleaning objects and generated Fortran modules. Architecture fixtures check exact ownership paths, forbidden cross-method imports and shared-module independence. No new CTest registration is added.

Current-patch Intel/Windows validation remains pending. The [architecture, full-diff audit and validation record](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/.dev/pr/river-extensions-review.md) distinguishes this revision's preservation checks from the scientific changes introduced relative to upstream.

## Remaining PR work and limitations

The distributable RS regression bundle will be added later in this PR; the current regional verifier requires a prepared local bundle. Comparison reports are awaiting curation.

Configured stage/bankfull heads enter the CFL depth calculation, whereas the inherited unconfigured outlet uses local depth alone. Adding `bankfull 0` can therefore change numerical trajectories despite the same physical head. A matched Magdalena diagnostic isolates this timestep effect; no accuracy improvement is claimed. The [numerical reference](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/local-inertial-routing.md#stability-controlled-timestep) and validation record state this distinction. Global and per-outlet slopes also retain different input precision.

Held corrections can add or withdraw substantial water during long gaps; decay is deferred. Finite level relaxation can retain a flow-dependent bias, and level assimilation requires a compatible station datum. Existing dry-cell, Courant and Froude assumptions remain relevant. Scientific documentation distinguishes published support for feedback/nudging from the specific implementation and its chosen defaults. Rating curves remain deferred.
