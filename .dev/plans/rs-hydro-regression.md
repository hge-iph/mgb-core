# RS-hydro regression fixture

Status: implemented as two CTest cases backed by the pinned
[regression-rs-hydro-v1 release](https://github.com/hge-iph/mgb-core/releases/tag/regression-rs-hydro-v1).
The source baseline is `7a59c607dc10b87c8ffc8bec730106d054624924`.
This replaces the earlier twelve-hour prototype and proposed seven-day design.

## Trajectory and preparation

Each method advances all 8,649 RS catchments for 168 hourly intervals,
15–21 May 2024. The inclusive end is 21 May 23:00 and the final checkpoint
closes at 22 May 00:00. Separate 14 May core preparation runs supply each
method's land and routing state. CI reads these prepared files directly;
reference generation, input extraction and RS-legacy execution remain offline.
Routing substeps, Courant settings and scientific equations retain their
ordinary model values. Both configurations use one thread.

Shared inputs contain regional geometry, land parameters, precipitation and
climatology. Native binary wind speed and direction are complete from 14 May
through the closing instant. Each method has its own configuration, station
table, seed state and expected products. The archive includes copies of the
tracked configurations and tables for reproduction from the source baseline.
The tracked overrides remain authoritative during regression staging.

`provenance/preparation.json` records source, executable hash, period, controls
and preparation timings. `provenance/coverage-audit.json` records independent
condition checks. The archive and every payload file have SHA-256 pins in
`tests/regression/rs_hydro_fixtures.json`. There is no input migration utility
or compatibility path for intermediate unpublished branch formats.

## Observation coverage

| Hours | Supplied observations | Regression behavior |
| --- | --- | --- |
| 0–23 | Regular samples | First valid readings act immediately. |
| 24–47 | Missing samples | The last inferred lateral rate is retained. |
| 48–71 | Six-hourly returns | Available samples update without a reading gate. |
| 72–95 | Regular samples | Recovery continues under moderate differences. |
| 96–167 | All Q/H observations withheld | A full 72-hour conditional hindcast retains physical forcing. |

The 29 inertial and 26 Muskingum rows include the 22 native natural-flow and
plant discharge feeds, shared feed 8337 at catchments 8337 and 8336, and
per-station factors 0.2, 2 and 3. A controlled valid zero at 7951 requests
withdrawal. A cold, entirely missing series at 8362 combines explicit NA,
timestamp-only records and omitted rows. An isolated sample at 7950 acts at
hour 12 and is followed by missing values.

Catchment 1 is a verified headwater; 2894 has two upstream contributors.
Their additional Q controls are frozen moderate perturbations of each
method's precursor hydrograph. Inertial H controls at 8402, 8465 and 8649
use small signed perturbations of precursor levels in the geometry datum.
The tested executable never creates its own observations. Muskingum receives
nonnegative Q observations only. Input checks verify the intended observation
times and cutoff; ledger checks establish additions, withdrawals, limiting,
first-reading updates, sparse return and retained gap flow.

All station rows have exactly `series_id catchment_id condition f`, implicitly
instantaneous. Assimilation checkpoints use `MGB_ASSIMILATION_STATE_V1` with
`series_id catchment_id condition flow` identities.

## Inertial boundary, wind and connection coverage

| Catchment | Input | Required behavior |
| --- | --- | --- |
| 6393 | Constant interpolated stage | Physical head condition. |
| 6422 | Varying interpolated stage | Import/export reversal. |
| 6819 | Instantaneous stage, gap and bankfull +0.25 m | Return and bankfull fallback. |
| 7374 | Interpolated Q ramp | Analytical interval integrals. |
| 7475 | Instantaneous signed Q, gap and slope 0.12 m/km | Import/export, slope fallback and donor-limited pulse. |
| 7687 | Standalone bankfull −0.25 m | Signed bankfull offset. |
| 8172 | Standalone slope 0.12 m/km | Slope condition. |
| 8529 | Unconfigured | Ordinary global outlet default. |
| 8649 | Constant interpolated Q −10 m3/s | Analytical import integral, co-located with H assimilation. |

The physical boundary and assimilation retain separate ledgers. Hydraulic
forcing remains active through the observation cutoff. Series include all
required interpolation endpoints. Offline counterfactuals replace missing
6819 stages with the numerical bankfull target, and missing 7475 Q with a
standalone slope from the same in-gap checkpoint. These establish the fallback
behavior independently of a zero unmet-volume flag.

Both cases select `use_wind_timeseries=1`. The existing REAL32
`wind_speed.bin` supplies land evapotranspiration and hydraulic stress.
Hydraulic mapping has four columns: catchment, river azimuth, stress
coefficient and direction series. The only extra hydraulic series is direction.
The fixture retains native speeds with calm hours 0–5; direction controls
include opposite 0/180 bearings, transverse flow and 360-degree normalization.
Sparse records exercise unlisted reaches, shared series and a zero coefficient
referencing an absent direction file. An offline wind-off run keeps land wind
forcing unchanged and establishes a hydraulic effect above the frozen Q bound.

The 1,032 connections include 1,031 native-geometry records alternating open and overbank modes plus a controlled open link from 7475 to 8649;
connection 1 has a controlled high dry sill. Both signs occur in both modes,
flows reverse from the seed state, and the dry sill stays closed. Saved
accepted face flows reconstruct the neighbor vector and cancel between
endpoints. Temporary offline tracing verifies joint channel/connection donor
limitation and reproduces production binary outputs; the CI executable has
no tracing instrumentation. Muskingum disables hydraulic boundaries, wind
stress and connections and exercises its supported Q-assimilation path.

## References and checkpoint replay

GNU Fortran 13.3 Release supplies the frozen references. Linux Intel ifx
2026.2 independently validates them. All enabled fields are finite and checked
at every catchment and outer interval:

- Inertial: Q, level, HAND-relative level, runoff, soil water, surface storage,
  flooded area and total water storage.
- Muskingum: Q, runoff, soil water and total water storage.

Both absolute and relative limits must pass. Fixed absolute bounds are
0.01 m3/s for Q; 0.001 m for levels; 0.001 mm for runoff, soil and surface
storage; 0.01 mm for total storage; and 0.0001 km2 for flooded area. Relative
limits are 0.001. The total-storage bound accounts for output/checkpoint
REAL32 precision: one ULP at 22,911 mm is 0.001953125 mm. This is a reviewed
fixed bound, not a threshold inferred automatically on each run.

Reference/replay ledger differences have a fixed 0.01 m3/s interval-average
ceiling: 36 m3 for an hourly record. Internal requested=accepted+unmet and
accepted=gross-positive−gross-negative identities retain 1e-6 m3 absolute or
1e-11 relative roundoff bounds. Prescribed Q integrals have dedicated tighter
bounds. Controller and connection reference rates have a fixed absolute
0.01 m3/s ceiling. Retained-flow and dry-sill checks remain separate.

Each case uses end-of-run hotstart mode 1. The 26-hour prefix writes a
checkpoint at 16 May 02:00, inside the gap. Its 24-hour resumed run reaches
the first returning observation at 17 May 00:00 and closes at 02:00. Binary
precipitation and wind records are sliced at the checkpoint; text series
retain dates. All replay products and water ledgers are compared with the
continuous trajectory. Identity-keyed assimilation and connection companions
are checked alongside the unchanged physical binary layouts.

REAL32 land-state serialization and inherited Muskingum source-component
attribution limit broader restart equivalence. This case establishes the
stated short gap/recovery contract within the fixed bounds. An earlier
January replay with larger dry-soil divergence remains a separate
investigation; it is not silently covered by this reference.

## CI and limits

The two cases reuse the release resolver, optional prepared-state staging
and binary comparison harness. A focused stdlib validator checks ledgers,
input coverage, checkpoints and replay. Existing upstream tests retain only
required interface compatibility changes; no new standalone scientific
process suites are introduced. There are ten CTest registrations.

The final local CTest cases, including staging, comparisons and replay, took
7.21 s inertial and 4.04 s Muskingum with GNU, and 6.35 s inertial and 4.13 s
Muskingum with Intel. Host contention and CI hardware affect wall times; the
logs retain actual timings. There is no timing assertion that changes
hydrological integration or causes runner-load failures.

The [published-fixture CI run](https://github.com/hge-iph/mgb-core/actions/runs/49832166067)
on Ubuntu 24.04 passed both RS cases with every main-run binary identical to
the reference. Complete case times were 12.04 s inertial and 6.95 s Muskingum,
including archive extraction, comparisons and restart replay. This exceeds
the approximate ten-second whole-case target on that runner; the local
model execution and the complete local case remain below ten seconds.
An anonymous fresh download verified the archive and all 94 files, and both
Linux compilers passed both cases using that published archive.

Both Linux compiler suites pass nine of ten registrations. The inherited
Magdalena inertial reference mismatch remains visible with its original
reference and tolerances. Current-patch Windows validation remains pending.
RS references establish core regression stability. The historical full-period
RS-legacy comparison and land-parity diagnosis are separate release assets;
their earlier outlet/wind setup and initial soil-weight mismatch do not
establish final-model parity or an accuracy improvement.
