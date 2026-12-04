# Hydraulic boundaries and observation assimilation

This change separates the two river responsibilities in source modules, inputs,
enable flags, packed series banks, ID namespaces and water ledgers. Generic
sampling, integration, timestamp parsing and text validation remain shared.
Mutable model state remains in the existing flat variable modules.

- `river_boundary_conditions` evaluates downstream hydraulic forcing and records
  signed exchange. `boundary_io` loads downstream records from `boundaries.txt`.
- `river_assimilation` qualifies observations and computes discharge PI and stage
  storage-relaxation corrections. Routing converts observed stage to target
  storage and applies the returned volume through continuity.
- `assimilation_io` loads `assimilation.txt` and `assimilation_series/`. Its
  `site_id catchment condition mode series_id [kp]` records carry no role or
  timescale. A supplied gain requires a labelled `kp` header.
- `boundaries_enabled` and `assimilation_enabled` operate independently, default
  to zero and require only their enabled files. An outlet can also host an
  assimilation site; IDs are unique within each role.
- `boundary_fluxes.txt` now reports hydraulic exchange (export positive), and
  `assimilation_fluxes.txt` reports artificial water (addition positive). The
  corresponding numerical columns preserve their previous units and signs.

The response time has one global definition:
`tau = assimilation_timescale_fraction * model_timestep`, default fraction 0.2.
The global instantaneous observation window defaults to three consecutive outer
steps. Per-site discharge Kp remains optional, default 4. Stage Kp is zero.
Incomplete windows hold the correction and PI residual. Interpolation bypasses
the window. Decay remains deferred: held corrections can add or withdraw water
through arbitrarily long gaps. Stage datum and finite relaxation can produce
bias; neither boundary forcing nor assimilation establishes observation truth.

`migrate_river_inputs.py` previews a one-shot conversion. Apply mode saves the
original replaced files in a timestamped backup. It preserves IDs, modes, series
and gains and derives the global fraction from uniform effective old response
times. Heterogeneous old timescales require an explicit global choice and list
every changed site's response before writing. There is no runtime mixed-file
fallback. Binary restart layouts and the V1 assimilation companion are unchanged;
older three/four-field companions remain readable.

## Validation

Linux x64, GNU Fortran 13.3, Release `build/gfortran`:

- CMake build, Fortran architecture/layout checks and whitespace checks pass.
- The existing model-settings suite has 32 checks, including independent flags,
  coincident outlet/observation IDs, rejected mixed rows and retired timescales.
- Five migration checks join the existing regression-harness suite. They cover
  preview immutability, backups, shared series, response-time conflicts, disabled
  flags and preflight failures without partial writes.
- All eight CTest registrations are unchanged. Seven pass. Magdalena inertial
  retains the known junction-width/reference mismatch: 230805 discharge, 1886
  level, 157799 total-storage and 53684 flooded-area samples outside tolerance.
  Expected results and tolerances were not changed. Magdalena Muskingum passes.
  All seven disabled-feature output streams match the frozen pre-separation
  executable byte for byte in fresh full Magdalena runs.
- The standalone RS verifier passes, including outlet stage/discharge/fallback,
  import/export, independent ledgers, incomplete observation windows and restart.
- Frozen pre-separation executable ecab550 and the separated implementation use
  equivalent inputs across twelve six-hour regional scenarios. Forty-eight
  comparisons match exactly: level/discharge files are byte-identical and both
  ledgers have identical numerical volumes. The scenarios include stage and
  discharge observations, simultaneous outlet/assimilation, wind, lateral faces,
  missing data and restarted held correction.

Disposable paired inputs, binaries, logs and the comparison manifest are under
`runs/river-separation/`. Current-patch Intel/Windows checks remain unavailable.
The distributed RS regression bundle and upstream documentation conflict
resolution remain subsequent PR work. Reports remain uncurated and unattached.
