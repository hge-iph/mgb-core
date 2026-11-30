# River extensions integration

The river extensions add general prescribed discharge and external stage boundaries,
wind stress, and open or overbank lateral connections to the modular core.
All four capabilities are implemented on `feature/river-extensions`, based on
`refactor/modularity` at `56524b1`. The three implementation branches are
`feature/river-boundaries`, `feature/river-wind` and `feature/river-connections`,
each developed by a GPT-6.1 Sol worker with high reasoning and reviewed during
integration. The existing core science remains the default when the three
routing switches are zero.
Rating curves, internal stage resets, forecast orchestration, and reservoir operating
rules remain deferred. Prescribed releases replace the active reservoir-specific path.

## Shared ownership

The integration branch owns coordinator, initialization, routing facade/kernel wiring,
aggregate donor acceptance, diagnostic serialization, documentation and combined tests.
Feature branches own their dedicated scientific helpers, input adapters and focused tests.
Each worktree builds independently. Types and public configuration are established before
parallel implementation, and feature commits are reviewed before integration.

`river_extension_types` defines time_series, boundary_definition, boundary_data,
river_boundary_conditions, wind_data, connection_geometry and connection_state.
The existing river owners contain those records:

- river_parameters owns wind and connections geometry.
- river_boundaries owns prescribed data and current evaluated conditions.
- river_state owns authoritative connections discharge.

The original face_q remains catchment-sized for the established main hotstart payload.
Connection state uses a separate ID-keyed companion and is sized by connection count.

## Time and input contracts

All new series contain exactly year month day hour value. Blank lines and # comments
are ignored. Timestamps increase strictly, values are finite, and files include closing
coverage through every interval actually advanced by core. There are no minute or valid
columns and no missing-value sentinels. Missing-data preparation remains external.

Series time is real64 seconds relative to simulation start, computed from integer calendar
day differences. Clock and model timestep precision otherwise retain core behavior.
`series_io` owns read_data_line, count_tokens, read_time_series(path,clock,data), and
validate_series_coverage(data,end_time). Scientific `river_series` owns series_value and
series_integral, with linear instantaneous and piecewise-constant interval-mean semantics.

The new integer routing switches default to zero: boundaries_enabled,
wind_stress_enabled and lateral_connections_enabled. Each requires routing_mode=1.
Other core routing and meteorology options retain their meanings.

## Boundary contract

input/boundaries.txt contains boundary_id catchment condition mode value_or_series.
Conditions are discharge or stage; modes are constant, instantaneous or interval_mean
(the last only for discharge). Series resolve to input/boundary_series/ID.txt.
Only one condition may target an outgoing connection. Stage applies only to external
outlets and uses the geometry elevation datum. Discharge may be signed and zero is valid.

The boundary helper evaluates discharge as the exact requested volume divided by substep
duration, and stage at substep start. Data diagnostics accumulate signed requested and
accepted volume plus absolute unmet volume by boundary and model interval.
The integration layer limits competing outgoing transfers proportionally to donor water
availability; each accepted internal transfer enters the receiving balance unchanged.
No bankfull storage cap or hidden state correction is introduced.

## Wind contract

input/wind_parameters.txt contains catchment river_azimuth_deg stress_coefficient
direction_series. Arrays are mapped by catchment; unlisted coefficients are zero.
Only direction files referenced by positive coefficients are loaded from
input/wind_direction/ID.txt. Direction is a meteorological
from bearing clockwise from north and is held at outer-interval start. Speed comes from
core's existing wind_speed field without changing ET handling. The scientific helper
returns a per-catchment momentum source -C*speed**2*cos(from-bearing), in m2/s2.
The inertial numerator receives dt_route times that source. Zero coefficients preserve
existing routing exactly.

## Connection contract

input/floodplain_connections.txt contains connection_id from to mode width_m distance_m
manning_n sill_elevation_m. Modes are open and overbank. Positive discharge follows the configured from/to order;
reverse flow chooses the opposite donor. The donor must be wet above the sill; overbank
also requires its water depth to exceed bankfull. Per-connection CFL constraints augment
the existing timestep. The helper proposes discharges using prior accepted history.
Aggregate donor acceptance and neighbor sums belong to the integration layer.

hotstart/connection_state_DATE.txt stores connection ID and real64 discharge. Restart
requires an exact matching ID set; old main restart bytes remain unchanged when disabled.
The integration wiring calls state IO alongside existing restart lifecycle calls.

## Verification

Validation completed on Debian 13 x64 with CMake 3.31.6:

- GNU Fortran 14.2.0, Release: all 28 CTests pass, including both Magdalena cases.
- Intel ifx 2026.2.0, Release: all 28 CTests pass, including both Magdalena cases.
- GNU Fortran 14.2.0, Debug with `-fcheck=all -fbacktrace`: all 28 CTests pass.
- Follow-up issue validation uses GNU Debug with
  `-fcheck=all -fbacktrace -ffpe-trap=invalid,zero,overflow`: all 28 CTests pass,
  including focused negative-outlet and dry-velocity regression cases for
  #19 and #20. The GNU and Intel Release suites also pass with these cases.
- Paired GNU Release executables, original `56524b1` versus integrated version:
  all four inertial binary outputs and all three Muskingum binary outputs are
  byte-identical with extensions disabled.
- Architecture check: 45 source files pass; all 40 Python architecture unit tests pass.
- Fortran formatting passes with fprettify 0.3.7; strict MkDocs build passes.

The normal build and test commands are:

```bash
FC=gfortran cmake -S . -B build/gfortran -DCMAKE_BUILD_TYPE=Release
cmake --build build/gfortran
ctest --test-dir build/gfortran --output-on-failure
FC=/opt/intel/oneapi/compiler/latest/bin/ifx cmake -S . -B build/ifx -DCMAKE_BUILD_TYPE=Release
cmake --build build/ifx
ctest --test-dir build/ifx --output-on-failure
FC=gfortran cmake -S . -B build/gfortran-check -DCMAKE_BUILD_TYPE=Debug \
  -DCMAKE_Fortran_FLAGS="-fcheck=all -fbacktrace"
cmake --build build/gfortran-check
ctest --test-dir build/gfortran-check --output-on-failure
python3 scripts/check_fortran_architecture.py
python3 -m unittest discover -s tests/architecture
python3 scripts/check_fortran_format.py src tests/science
mkdocs build --strict
```

Focused tests cover exact boundary volume integration across knots and uneven
substeps, strict input rejection, wind projection and zero-stress identity,
open/overbank activation, connection CFL, more faces than catchments, ID-keyed
restart, joint donor sharing, reverse-flow donors and closed-domain exchange.
The executable integration test loads all new inputs, checks boundary volumes,
writes and resumes the connection companion, and rejects removed series columns.

Integration review corrected zero-coefficient direction loading, invalid wind
speed acceptance, an unintended wind insertion in the dormant face kernel,
zero-face access to unallocated geometry, list-directed repetition syntax,
zero-wind activation of the donor limiter, and stale lateral sums after loading
a restart with the new connections disabled.

## Remaining scientific scope

The former reservoir-specific release, topology/geometry edits and bankfull cap
are removed. Disabled legacy namelist keys remain accepted at their defaults
for existing configuration compatibility; active use fails with migration guidance.
The existing Muskingum substitution input remains separate.

Incoming routed transfers are credited at the end of the explicit substep.
The joint donor limit does not revise core land/river vertical-flux accounting,
initial flooded-area behavior or main restart omissions of ET memory and
previous outer discharge. Routing-only new connection history has continuation
coverage; complete land/ET split-run equivalence remains deferred. Windows was
not available for validation in this implementation session.

## Open-issue coverage

PR #28 resolves #19 by removing the reservoir-specific `-2` topology edits and
using the current catchment geometry for every negative outlet index. A
focused contract passes `-2` directly under fixed-level and positive-slope
conditions to retain bounds-checking coverage of the former failure.

PR #28 resolves #20 by setting velocity to zero at zero flow depth, including
when a prescribed discharge overrides the momentum candidate. Focused dry
outlet cases check the discharge phase and finite continued routing state.

The full MGB-SA integration fixture (#15), stage-area-volume formulation (#23),
channel-width averaging (#24) and documentation-theme evaluation (#27) remain
outside this implementation. Closing references belong to the PR so #19 and
#20 close when the implementation reaches the default branch.

## Clean replacement checkpoint (2026-11-30)

The correction replaces the feature-dependent inertial path with one donor acceptance
and continuity algorithm. Definitions and series reside in `river_types`; transient
conditions remain local to the step; boundary volumes reside in `diagnostics%river`.
Shared boundary evaluation serves both methods. Method directories own their numerical
helpers, with architecture checks prohibiting cross-method dependencies.

Muskingum-Cunge uses exact prescribed segment integrals, separate left/right transfer
traces, proportional component debits and donor shortage diagnostics. Its cold start
retains natural initial discharge and seeds component storage from the MC relation
`K * reach_count * Q`; a boundary request does not create initial water. Natural
first-reach recurrence includes the stored upstream-node correction required by a
discontinuous trace, and bounded evaporation is included in serialized upstream history.
The focused knot, confluence, shortage, zero-flow, split-interval and two-step evaporation
contracts close water budgets and the natural MC storage identity to `1e-10 m3`.

GNU builds and all 28 non-basin tests pass at this checkpoint. The inertial Magdalena
regression passes. Conservative MC accounting exposes a legacy negative coefficient
(`c_current = -0.007250660933`) at catchment 113: the old node-discharge clipping creates
water, leading to a 0.587943306 m3 deficit on step 408, segment 6. The next numerical
correction constrains K to the admissible coefficient interval. Reference files and
comparison tolerances remain unchanged.

### MC coefficient correction and basin evidence

The existing fixed routing timestep and bounded X now constrain K to
`dt / (2 * (1-X)) <= K <= dt / (2*X)`. All coefficients are finite,
nonnegative and sum to one within floating-point precision. This adjustment changes
effective routing travel time. Material negative discharge is an explicit error;
only a scale-derived 128-epsilon residual may be zeroed.

Natural component totals are reconciled each segment to the recurrence's storage
`sum(K * (X*Q_up + (1-X)*Q_down))`, with an error bound of
`128*epsilon*max(1 m3, sum(abs(pre-transfer component stores)), assigned inflow m3)`.
Any larger discrepancy aborts. Controlled outgoing faces keep their independent
accepted-volume component budget and receive no history-based reconciliation.

The full GNU MC Magdalena simulation completes. Its accumulated signed component
roundoff is -0.009962685808 m3, absolute accumulated roundoff is 0.022326767412 m3,
and the largest single reconciliation is 2.384185791e-7 m3. Discharge differs from
the pinned reference by at most 56.686 m3/s; 146444 values fail the unchanged strict
absolute-or-relative comparison. Land runoff and total-water-storage outputs remain
bitwise identical. The output reference and tolerances are unchanged. Focused
contracts cover both K bounds, X=0.5, pulse/ramp positivity and volume conservation.
