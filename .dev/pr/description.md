Ports RS downstream stage/discharge forcing, directional wind and floodplain exchange into the modular river model. Local Q observations infer lateral flow in both routing methods; local-inertial routing also supports level-to-storage relaxation. Physical boundary exchange and artificial assimilation water have independent ledgers.

Closes #19. Closes #20. Stacked on #26, targeting `refactor/modularity`.

## River behavior

- Downstream inertial outlets accept stage or signed Q, instantaneous or interpolated, with explicit bankfull/slope fallbacks. Rio Grande uses the ordinary outlet default. Constant external stage supplies a hydraulic head; local stage responds through the gradient.
- Assimilation input is exactly `series_id catchment_id condition f`. Both Q and H use `h/(tau+h)`, with `tau=f*model_timestep`, first-reading updates and implicitly instantaneous observations. Missing readings retain the inferred lateral correction. Shared series can have independent catchments and response factors. The proportional Q term, global response factor and reading gate are removed.
- Corrections enter continuity as signed lateral water with bounded withdrawals and accepted-flow feedback. Requested, accepted, unmet and gross volumes are reported separately from physical boundary exchange. Momentum retains its physical role.
- Wind stress uses the existing meteorological speed; only direction has an extra hydraulic time series. The RS cases use binary speed for both land evapotranspiration and hydraulic stress. Sparse four-column wind mappings support shared directions and zero coefficients.
- Open and overbank connections support signed exchange, sill geometry, accepted momentum, connection timestep constraints and shared channel/connection donor acceptance.
- Existing binary hotstart layouts are preserved. Identity-keyed first-version assimilation and connection companions retain controller and face state. There is no migration support for intermediate formats from this unpublished branch.

Method-specific integration and storage adapters remain in `local_inertial/` and `muskingum_cunge/`. Shared modules own time-series kernels and Q feedback; existing I/O modules own inputs, output and serialization, and the five flat variable modules own mutable storage.

[Assimilation equations](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/river-assimilation.md) · [Boundaries](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/river-boundaries.md) · [Wind](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/wind-stress.md) · [Connections](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/model/lateral-connections.md) · [Input reference](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/docs/architecture/io-reference.md)

## Regression data and validation

The [RS-hydro v1 release](https://github.com/hge-iph/mgb-core/releases/tag/regression-rs-hydro-v1) supplies hash-pinned shared inputs, method-specific prepared states and frozen core references from `7a59c607dc10b87c8ffc8bec730106d054624924`.

Two new CTest cases run all 8,649 catchments for 15–21 May 2024: 168 hourly intervals, with a full-day observation gap, sparse returns and a final 72-hour observation cutoff. They cover plant/natural Q, valid zero, an isolated observation, entirely missing input, headwater/confluence updates and shared series. Inertial additionally covers H, physical outlets, wind and 1,032 connections. Each case stores every hourly reference at 72 selected catchments, checks full-network output shape/finiteness and water ledgers, and replays a checkpoint across the gap and first returning observation. The archive is 8.76 MB, with unchanged model inputs, prepared states, numerical values and tolerances. Selection roles and fixed bounds are recorded in the release and [fixture record](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/.dev/plans/rs-hydro-regression.md). CI downloads both basin archives anonymously and verifies archive/per-file hashes.

Linux x64 GNU Fortran 13.3 and Intel ifx 2026.2 Release builds pass both RS cases and their replays. Nine of ten CTests pass on both compilers. The existing Magdalena Muskingum reference passes; the inertial reference retains its documented inherited junction-width mismatch. Its references and tolerances are unchanged. Paired disabled-feature outputs against upstream `23f1a39` are byte-identical under the recorded GNU conditions. Architecture, layout, harness and strict MkDocs checks pass. Current-patch Windows validation remains pending.

Inherited tests retain required compatibility changes for moved modules and retired interfaces. New harness tests cover prepared-state staging, binary forcing offsets, ledger rejection/bounds, compact catchment mapping, full-network shape/finiteness and checkpoint identity. There are no new standalone process-contract suites.

## Numerical limits

Held corrections can add or withdraw substantial water during long gaps. Level assimilation requires a compatible datum and finite relaxation can retain flow-dependent bias. Configured boundary heads can change CFL steps relative to the inherited unconfigured outlet even at the same physical head. REAL32 land checkpoints and inherited Muskingum source attribution limit broader restart equivalence; the fixture establishes its stated short gap/recovery contract. Existing dry-cell, Courant and Froude assumptions remain relevant.
