# RS-hydro regression fixture

Status: design for both routing methods. Input curation, condition coverage,
accepted references and CI integration remain pending. This supersedes the
earlier twelve-hour, inertial-only prototype.

## Seven-day trajectory and budget

Each method advances all 8,649 RS catchments for 168 hourly intervals. The
last interval starts at hour 167 and closes at hour 168; the inclusive
simulation_end value is start plus 167 hours. The inertial case targets
approximately ten seconds including output checks and its restart replay
on the measured environment. The curated case also needs a CI timing check.
Routing substeps, Courant settings and scientific equations retain their
model values.

The current duration pilot runs 2-8 January 2023 from separate one-day
core preparation runs. GNU Fortran 13.3 Release, Linux x64 and one thread
give these local medians over three executions:

| Method | Model execution | Existing binary comparison |
| --- | --- | --- |
| Local inertial | 2.96 s | 2.44 s for eight fields |
| Muskingum-Cunge | 1.75 s | 1.24 s for four fields |

The pilot includes Q and H updates, per-station factors, shared observations,
a 24-hour gap, sparse recovery and a final 72-hour cutoff. It establishes
duration affordability. The hydraulic variations below still require curation
and actual evidence that their conditions occur. No reference is accepted yet.

## Shared data and separate prepared states

Both methods share raw regional geometry, land parameters and time-aligned
meteorological inputs. Each has its own configuration, assimilation table,
core-generated prepared state and expected outputs. Inertial preparation uses
its HRU redistribution and hydraulic storage; Muskingum preparation uses its
own HRU fractions, reach counts and recurrence state.

Preparation runs offline and records source, executable, inputs, dates and
hashes. CI reads those prepared files directly. Assimilation checkpoints use
MGB_ASSIMILATION_STATE_V1 with series_id catchment_id condition flow records.
There is no converter or compatibility path for intermediate branch formats.

The chosen window and seed must support active open and overbank transfers,
nonzero channel flow and moderate observation differences. A wetter window
can replace the January duration pilot if necessary; the final case is timed
again after curation.

## Observation history and forecast in both methods

| Hours | Inputs | Required evidence |
| --- | --- | --- |
| 0-23 | Regular observations | First valid observations act immediately. |
| 24-47 | A full-day gap at selected sites | Retained flow continues while other sites remain observed. |
| 48-71 | Sparse returns, including six-hourly samples | Each available sample updates immediately. |
| 72-95 | Regular observations resume | Recovery remains finite under moderate differences. |
| 96-167 | Every Q and H observation withheld | A complete 72-hour forecast with physical forcing active. |

Sites cover valid zero, an entirely missing cold series, an isolated reading,
shared series at two catchments, and response factors such as 0.2, 2 and 3.
At least one retained flow is nonzero in the prepared checkpoint. Both signs
of accepted assimilation water and a bounded withdrawal must occur.

Both methods receive natural-flow and reservoir-plant discharge observations.
Muskingum includes a verified headwater, an ordinary recurrence reach and a
confluence with upstream/downstream observations. Its observed Q is nonnegative.
Inertial also receives level observations at Taquari and another suitable
station, in the geometry datum. All observation tables have the four columns
series_id catchment_id condition f and implicitly instantaneous timing.

Controlled H observations may use a frozen precursor trajectory with small
signed perturbations. Target values belong to the archive; the tested
executable never generates its own observations.

## Inertial downstream conditions

These outlet locations are candidates from the earlier prototype. Final
curation verifies each condition and its actual hydraulic effect.

| Catchment | Condition | Required evidence |
| --- | --- | --- |
| 6393 | Constant interpolated stage | Equal endpoints and physical exchange. |
| 6422 | Varying interpolated stage | Both import and export. |
| 6819 | Instantaneous stage with gaps | Missing rows/values and bankfull-offset fallback. |
| 7374 | Interpolated Q with flat and ramp intervals | Known constant and varying request integrals. |
| 7475 | Instantaneous signed Q | Import, export, a short donor-limited request and slope fallback. |
| 7687 | Standalone bankfull fallback | Signed offset from bankfull. |
| 8172 | Standalone slope fallback | Positive downstream slope. |
| 8529 | Linear rating | Below-threshold zero and above-threshold export. |
| 8649 | Constant interpolated signed Q | A known constant import integral. |

A local level observation at the rating outlet supplies modest target levels
above and below its threshold. This exercises the coincident observation and
physical boundary while keeping their water ledgers separate. Observation
cutoff leaves physical boundaries active. Series retain their bracketing
interpolation endpoints across the complete run.

Checks establish requested = accepted + unmet, boundary accepted = exported -
imported, and assimilation accepted = added - withdrawn. Boundary integrals
have independently computed expectations from the supplied series.

## Wind and lateral exchange

Selected inertial catchments use independent hydraulic wind speed; others use
the four-column meteorological-speed path. Coverage includes calm conditions,
nonzero stress, 180-degree reversal, transverse direction, shared series,
360-degree direction, and zero coefficient with absent referenced files.
Wind inputs are complete valid series. Any source-data filling occurs offline
with provenance; runtime missing-value filling is not implemented.

Connections cover open and overbank modes, a controlled dry sill, both flow
signs, reversal and competition between channel/connection withdrawals from
a shared donor. Accepted pair transfers cancel at their endpoints. Saved
connection flows reconstruct the neighbor-flow vector.

Muskingum disables boundaries, wind stress and lateral connections. It covers
the supported discharge-assimilation path.

## Whole-network references and restart replay

Every catchment and outer interval is compared. Initial reference selection:

- Inertial: discharge, level, HAND-relative level, runoff, soil water,
  surface-water storage, flooded area and total water storage.
- Muskingum: discharge, runoff, soil water and total water storage.

Each case also runs a 26-hour prefix and resumes its generated checkpoint for
24 hours. The checkpoint falls inside the long observation gap; the replay
then reaches the first returning observation at hour 48. Prefix and resumed
runs use ordinary end-of-run checkpoints. The resumed output window and
ledgers are compared with the corresponding continuous window. Controller
identities, retained rates and inertial connection state are validated.
The full seven-day reference independently covers the final 72-hour cutoff.

Restart tolerances are fixed and reviewed with the REAL32 runoff-checkpoint
precision and nonlinear land behavior in view. Bitwise equality is not
assumed. A longer exploratory replay showed soil-water differences reaching
about 0.11 mm and requires further cause assessment; it does not supply an
automatically accepted tolerance. The short replay establishes the stated
gap/recovery contract, rather than whole-week restart equivalence. Measured
errors never become per-run acceptance thresholds.

Coverage curation identifies actual sites, times, signs and accepted volumes.
Enabled switches alone do not establish coverage. Temporary tracing may
verify conditions offline; CI runs the ordinary production executable.

## CI integration and provenance

The two requested RS cases reuse the fixture resolver and binary comparison
harness. Required shared changes are RS archive paths, optional hotstart
staging, and focused ledger/checkpoint validation. There is no new collection
of standalone process-contract executables.

A separately pinned archive contains shared inputs, both prepared states and
reviewed references. CI verifies archive/per-file hashes and uses cached
downloads. Warmup, source-data preparation, plotting and RS-legacy execution
remain offline. Magdalena references and tolerances remain unchanged.
Inherited tests retain required interface compatibility changes.

References preserve reviewed core behavior. RS-legacy remains separate
diagnostic context because its land and reservoir accounting differ.

## Investigation artifacts

The current duration pilot is retained under:

    /home/rb/projs/scratch/mgb-core/rs-hydro-week-candidate-20261216-7aqflf8g/

The timings.json and restart-probe-short.json files record execution and the
proposed short replay. restart-probe.json retains the longer investigation.
observed-pilot-coverage.json records observed pilot conditions. In particular,
the operational pilot has only open connections and no nonzero rating-law
export. The curated fixture must explicitly add active overbank transfers,
a dry sill and rating-threshold crossings before references are accepted.
The earlier report in runs/reports/rs-hydro-single-run.html is historical:
its controller settings and absent runnable prototype are superseded.
