# RS-hydro regression fixture

Status: proposal for both routing methods, with prepared hot-starts and a
split replay. A May prototype exercises the boundary, wind and connection
conditions below. Final observation controls, numerical acceptance limits,
reference packaging and CI integration remain pending. This supersedes the
earlier twelve-hour, inertial-only prototype.

## Seven-day trajectory and budget

Each method advances all 8,649 RS catchments for 168 hourly intervals. The
last interval starts at hour 167 and closes at hour 168; the inclusive
simulation_end value is start plus 167 hours. The inertial case targets
approximately ten seconds including output checks and its restart replay
on the measured environment. The curated case also needs a CI timing check.
Routing substeps, Courant settings and scientific equations retain their
model values.

The proposed window is 15-21 May 2024, following separate one-day core
preparation runs on 14 May. Raw wind speed and direction are complete through
the closing time on 22 May. GNU Fortran 13.3 Release, Linux x64 and one thread
give these local prototype timings, with one execution per method:

| Method | Model execution | Existing binary comparison |
| --- | --- | --- |
| Local inertial | 3.00 s | 2.40 s for eight fields |
| Muskingum-Cunge | 1.75 s | 1.21 s for four fields |

The prototype includes Q and H updates, per-station factors, shared
observations, a 24-hour gap, sparse recovery and a final 72-hour cutoff.
The inertial prefix, resumed run and replay comparison add about 1.44 s;
with staging, the measured case remains near seven seconds. Intel ifx
2026.2 also completes both main runs. No reference is accepted yet.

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

The May prototype supports active open and overbank transfers, nonzero
channel flow and moderate controlled level differences. The final observation
controls below are added before references and initial states are frozen;
the complete curated case is timed again.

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
Catchment 1 is a verified headwater and catchment 2894 has two upstream
contributors. Additional Q controls there exercise the Muskingum headwater
and ordinary confluence paths. Their frozen targets use moderate perturbations
of method-specific precursor flows. Site 8362 supplies an entirely missing
cold series; site 7950 supplies one isolated reading. These four additional
controls remain to be included in the final archive. Muskingum observed Q is
nonnegative. Inertial also receives H at Taquari 8402, station 8465 and outlet
8649, in the geometry datum. All observation tables have the four columns
series_id catchment_id condition f and implicitly instantaneous timing.

Controlled H observations may use a frozen precursor trajectory with small
signed perturbations. Target values belong to the archive; the tested
executable never generates its own observations.

## Inertial downstream conditions

The May prototype uses eight configured outlets and retains the ordinary
global outlet default at 8529. Its input conditions are:

| Catchment | Condition | Required evidence |
| --- | --- | --- |
| 6393 | Constant interpolated stage | Equal endpoints and physical exchange. |
| 6422 | Varying interpolated stage | Both import and export. |
| 6819 | Instantaneous stage with gaps | Missing rows/values and bankfull-offset fallback. |
| 7374 | Interpolated Q with flat and ramp intervals | Known constant and varying request integrals. |
| 7475 | Instantaneous signed Q | Import, export, a short donor-limited request and slope fallback. |
| 7687 | Standalone bankfull fallback | Signed offset from bankfull. |
| 8172 | Standalone slope fallback | Positive downstream slope. |
| 8529 | Unconfigured outlet | Ordinary model-wide slope/bankfull default. |
| 8649 | Constant interpolated signed Q | A known constant import integral. |

A local H observation at 8649 coincides with its prescribed physical import.
The physical boundary and assimilation retain separate water ledgers.
Observation cutoff leaves physical boundaries active. Series retain their
bracketing interpolation endpoints across the complete run.

Checks establish requested = accepted + unmet, boundary accepted = exported -
imported, and assimilation accepted = added - withdrawn. Boundary integrals
have independently computed expectations from the supplied series.

## Wind and lateral exchange

Both configurations set use_wind_timeseries=1. The existing wind_speed.bin
contains one REAL32 value per catchment per hour and supplies the same speed
to land evapotranspiration and hydraulic stress. Preparation extracts the
native Input/wind.bin records for the chosen period into this canonical
core file. Hydraulic wind input has exactly four columns: catchment,
river_azimuth_deg, stress_coefficient and direction_series. Only direction
has an additional hydraulic time series.

The prototype freezes the native A801 speed/direction data, with controlled
calm speed during hours 0-5 and opposite direction bearings during hours
6-11 and 12-17. Remaining samples retain their source values. Final controls
also cover transverse direction, 360-degree normalization, shared series,
unlisted reaches and a zero coefficient referencing an absent direction
file. All binary speed and text direction samples are finite. The complete
May window needs no missing-data filling.

The 1,031 prototype connections include open and overbank modes and one
controlled high dry sill. At the end, 102 overbank connections carry water,
both signs occur in both modes, and 153 connections have reversed since
the prepared state. The dry connection carries exactly zero. Saved flows
reconstruct the final neighbor vector exactly. Final curation also checks
the selected shared-donor competition explicitly. Accepted pair transfers
cancel at their endpoints.

Muskingum disables boundaries, wind stress and lateral connections. It covers
the supported discharge-assimilation path.

## Whole-network references and restart replay

Both cases use hotstart_read_mode=1 and hotstart_write_mode=1. Each prepared
bundle contains runoff_state_2024051500.bin, inertial_state_2024051500.bin
and assimilation_state_2024051500.txt. The inertial bundle also contains
connection_state_2024051500.txt. The core binary layouts remain unchanged.
Wind speed and direction are forcing, so there is no wind-state companion.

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
The prefix writes its checkpoint at 16 May 02:00. The replay starts at that
time and ends at 17 May 02:00, including the first returning observation at
17 May 00:00. Every enabled binary is sliced at the restart time, including
both precipitation.bin and wind_speed.bin. Timestamped text series retain
their calendar dates. Final main-run checkpoints close at 22 May 00:00.

Restart tolerances are fixed and reviewed with the REAL32 runoff-checkpoint
precision and nonlinear land behavior in view. The May replay has maximum
discharge differences of 0.000122 m3/s in inertial routing and 0.000977 m3/s
in Muskingum; its maximum soil-water difference is 0.0000611 mm. These are
diagnostic values, not automatically accepted tolerances. The earlier
January replay reached about 0.11 mm in dry soil and remains a separate
investigation. The short replay establishes the stated gap/recovery
contract. Broader equivalence of inherited Muskingum source-attribution
components is outside this checkpoint contract. Measured errors never
become per-run acceptance thresholds.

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

The current May prototype and paired removal checks are retained under:

    /home/rb/projs/scratch/mgb-core/river-final-inputs-20261216-2foa0cly/

The timings.json, restart-probe-short.json and verification.json files record
execution, hot-start differences and exercised conditions. All eight inertial
and four Muskingum binary outputs match the pre-removal executable byte for
byte under identical current-format inputs. The earlier January and September
reports are historical; their old outlet/wind setup and controller settings
are superseded.
