# Per-station instantaneous assimilation and RS comparison

The final input simplification removes the earlier outlet Q(H) condition and
the separate hydraulic wind-speed bank. The Rio Grande stage-to-flow conversion
was misclassified as an outlet boundary in the earlier experiment. The revised
May prototype uses physical stage/discharge boundaries, the ordinary default
at Rio Grande, and binary meteorological speed shared by land and river stress.
All twelve binary fields match the pre-removal executable under identical
revised inputs. Both methods read prepared hot-starts, write final states and
complete the gap/recovery restart replay with rainfall and wind records sliced
at the checkpoint time. The new inputs and coverage evidence are recorded in
the RS-hydro design; archived comparisons retain their original configuration.

The assimilation table contains `series_id catchment_id condition f`. Discharge and level use the common weight `h/(f*model_timestep+h)`, with per-station response factors and immediate instantaneous observations. Gaps retain the inferred lateral rate. Assimilation companions use the first-version `series_id catchment_id condition flow` schema. Inputs and checkpoints use the new formats directly.

Downstream inputs supply physical stage or discharge conditions and their
fallbacks. Hydraulic wind uses the existing meteorological speed field and
adds direction-only series. The RS fixture selects binary wind speed for
both land evapotranspiration and river stress. Binary physical hotstart
layouts and the eight inherited CTest registrations remain unchanged.

Tests now retain the upstream `refactor/modularity` cases, with compatibility changes for moved module paths, forcing allocation and retired reservoir interfaces. The added feature tests and local RS verifier have been removed. Their earlier validation below is historical experiment evidence; a replacement RS-hydro regression is being designed.

Conversion support for intermediate branch formats has been removed. The
first assimilation checkpoint format is `MGB_ASSIMILATION_STATE_V1` with
series, catchment, condition and retained flow. Fresh 24-hour enabled runs
reproduce all eight inertial and four Muskingum binary fields byte for byte
against the pre-cleanup runs. The [RS-hydro design](../plans/rs-hydro-regression.md)
uses both routing methods over seven days, with a 24-hour observation gap,
sparse recovery, a 72-hour cutoff and a short restart replay. References
remain pending condition coverage and tolerance review.

The historical 2023–2024 experiment used the earlier outlet and separate hydraulic wind-speed setup. Its scripts, source snapshots, input/output hashes, both ordinary simulations, station hydrographs and all-catchment metrics are under:

```text
/home/rb/projs/scratch/mgb-core/assimilation-core-rs-2023-2024-20261216/
```

The report entry is `report/index.html`; `report/evaluation.md` records methods, equations, numerical differences, coverage, metrics and limitations. The comparison includes all 8,649 catchments and 204 target entries; 63 discharge targets are independent of the assimilation feeds. The final report distinguishes independent validation from fit to assimilation inputs, includes all missing periods, and records artificial-water totals. Native reservoir rating/storage resets remain active only in legacy. Results support a simpler, explicit interface and accounting; they do not establish a universal accuracy improvement.

The subsequent runoff diagnosis is in `/home/rb/projs/scratch/mgb-core/runoff-parity-diagnosis-20261216/diagnosis.html`. Controlled land-only replays isolate inherited HRU redistribution, dynamic flooded-area masking and the saturation-vapour coefficient as the dominant local-runoff differences. Matching those three choices reduces global local-runoff RMSE from 1.0800 to 0.000543 m3/s. This isolates local generation differences; it does not establish routed-discharge equivalence or validate either land formulation. In particular, copying native per-HRU hotstart states across redistributed weights changes catchment-integrated soil storage.

Linux x64 GNU Fortran 13.3 Release builds, architecture/layout checks and strict MkDocs pass. Seven of eight inherited CTests pass. The inherited Magdalena inertial fixture mismatch reproduces its pre-change counts, and its four enabled outputs are byte-identical before/after. A diagnostic repeat checks land infiltration and raw continuity volumes before clamps for every catchment over the full period and reproduces five production binary fields and both ledgers exactly. Initial native floodplain-only area is converted into core channel-inclusive wetted area while preserving river water volume; the later diagnosis identifies the separate soil-storage weighting mismatch. Linux Intel ifx 2026.2 also builds and passes seven of eight CTests, with its pre-change inertial outputs reproduced byte for byte. Windows validation remains pending.
