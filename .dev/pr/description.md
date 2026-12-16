Ports RS downstream forcing, wind and floodplain exchange into the modular core. Local observations adjust signed lateral water through continuity, with explicit accounting of additions and withdrawals. Downstream stage/discharge conditions control the external boundary; interior observations infer signed artificial lateral flow through continuity while the river momentum equation keeps its physical role.

This is a substantial extension of the RS functionality: reusable time series replace case-specific switches, hydraulic boundaries and assimilation have independent ownership, artificial water is accounted explicitly, and observation gaps and restarts preserve controller state. These improvements concern model behavior, numerical accounting and usability; observational skill still depends on geometry, datum, forcing and station response selection.

Closes #19. Closes #20. Stacked on #26: this PR targets `refactor/modularity`; #26 separately targets `fix/explicit-model-settings`.

## Implemented behavior

- **Downstream hydraulics:** inertial outlets accept stage or signed discharge time series, including constant targets and varying external stages. The inherited global slope/bankfull condition remains active with the extension disabled. Missing instantaneous forcing uses the configured bankfull-offset or surface-slope fallback. A constant external stage supplies a hydraulic head; the simulated outlet-cell stage responds to the resulting gradient. Muskingum-Cunge retains network-derived reach inflow and has no downstream hydraulic input.
- **Local observation assimilation:** both routing methods use integral discharge feedback with per-station response factors; inertial routing also maps observed level to storage and applies implicit storage relaxation. Both enter continuity as signed lateral water, with available-water withdrawal handling, accepted-flow feedback during updates, and separate requested/accepted/unmet water accounting. No upstream state replacement or graph traversal is introduced.
- **Missing observations:** assimilation is implicitly instantaneous, with the first valid observation active immediately. Both level and discharge use `h/(tau+h)`, where `tau=f*model_timestep` is configured per station. Missing observations retain the last inferred lateral flow.
- **Wind and floodplain connections:** directional wind stress uses the core meteorological speed, with sparse/shared direction series. The RS fixture selects `wind_speed.bin`, shared by land evapotranspiration and hydraulic stress. Explicit open/overbank connections support signed transfers, sill geometry, accepted momentum and connection timestep constraints. Wind and lateral exchange are independently enabled. Competing channel/connection withdrawals share donor-water acceptance.
- **Restarts and architecture:** binary state layouts are preserved. Assimilation companions retain flow keyed to series, catchment and condition; lateral companions preserve connection state. Routing methods have separate directories and own their numerical integration and storage adapters. Shared modules contain time-series kernels and discharge assimilation; stage relaxation, boundaries, wind and lateral exchange belong to the inertial method. Model output and restart serialization remain in the existing I/O owners; mutable storage stays in the five flat variable modules.

[Assimilation equations, rationale and limitations](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/river-assimilation.md) · [Hydraulic boundary equations and fallback](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/river-boundaries.md) · [Wind](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/wind-stress.md) · [Lateral connections](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/lateral-connections.md)

## Inputs and accounting

`boundaries_enabled` controls `boundaries.txt` and `boundary_series/`. `assimilation_enabled` independently controls `assimilation.txt` and `assimilation_series/`. Each defaults to zero. A downstream outlet can also host an assimilation site; identifiers are unique within each role.

The assimilation table contains exactly `series_id catchment_id condition f`. A positive finite `f` sets each station's response time; there is no global response factor, proportional term or observation gate. A series may serve several catchments with distinct response factors.

`boundary_fluxes.txt` reports physical boundary exchange, positive for export. `assimilation_fluxes.txt` reports artificial water, positive for addition. Both record interval requested, accepted and signed unmet volumes, together with gross volumes in each direction.

The extensions require the new input files described in the [I/O reference](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/architecture/io-reference.md). Assimilation checkpoints use one first-version schema. Intermediate formats from this unpublished branch have no compatibility or conversion support.

The [migration reference](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/migration/overview.md#river-boundary-and-substitution-migration) distinguishes the retained outlet default from retired reservoir release replacement, storage caps and geometry/topology changes. Local feedback is a deliberate scientific replacement; it does not reproduce exact substitutions.

## Validation

Current checks use Linux x64, GNU Fortran 13.3, CMake Release:

- Matched runs against unmodified upstream PR #26 (`23f1a39`) reproduce all seven Magdalena output streams byte for byte with extensions disabled: 458 catchments, 1,314 daily records, identical forcing and cold-start conditions, GNU Fortran 13.3 Release. A positive-global-slope inertial pair is also byte-identical. Both revisions pass the Muskingum reference and show the same inherited inertial reference mismatch; references and tolerances are unchanged.
- Build, architecture, Fortran layout and strict MkDocs checks pass. The eight inherited CTest registrations are unchanged; seven pass. All seven disabled-feature Magdalena streams also match frozen pre-revision `7d57288`, independently verifying preservation through the architecture revision.
- Tests retain the upstream cases with the required compatibility changes for moved modules and retired reservoir interfaces. Branch-added feature tests and the local RS verifier have been removed; enabled-feature regression coverage is being designed as an RS-hydro fixture.
- Historical 2023–2024 diagnostic runs used the earlier outlet and separate hydraulic wind-speed setup and cover all 8,649 RS catchments and all 204 target entries with the same rainfall, land/hydraulic wind and 22 discharge feeds. Legacy retains native reservoir rating-curve storage treatment; core uses lateral assimilation. Subsequent land-only replays isolate substantial inherited differences in the saturation-vapour formula, HRU weighting and flooded-area masking. Copying per-HRU hotstart arrays across different HRU weights did not preserve catchment-integrated soil storage. These runs diagnose differences rather than establish an accuracy improvement.

The build was repeated after cleaning objects and generated Fortran modules. The production architecture checker enforces ownership paths and permitted dependencies. No new CTest registration is added.

Linux Intel ifx 2026.2 also builds and passes seven of eight inherited tests; its inertial fixture mismatch and four enabled outputs reproduce the pre-change build. Current-patch Windows validation remains pending. The [architecture, full-diff audit and validation record](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/.dev/pr/river-extensions-review.md) distinguishes this revision's preservation checks from the scientific changes introduced relative to upstream.

## Remaining PR work and limitations

The RS-hydro regression fixture is being designed. Its reference and input curation remain pending. The full-period comparison and land-parity diagnosis are retained as scratch investigation artifacts; earlier reports remain historical evidence.

Configured stage/bankfull heads enter the CFL depth calculation, whereas the inherited unconfigured outlet uses local depth alone. Adding `bankfull 0` can therefore change numerical trajectories despite the same physical head. A matched Magdalena diagnostic isolates this timestep effect; no accuracy improvement is claimed. The [numerical reference](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/local-inertial-routing.md#stability-controlled-timestep) and validation record state this distinction. Global and per-outlet slopes also retain different input precision.

Held corrections can add or withdraw substantial water during long gaps; decay is deferred. Finite level relaxation can retain a flow-dependent bias, and level assimilation requires a compatible station datum. Existing dry-cell, Courant and Froude assumptions remain relevant. Scientific documentation distinguishes published support for feedback/nudging from the specific implementation and its chosen defaults. Legacy reservoir rating-curve storage resets remain outside core assimilation.
