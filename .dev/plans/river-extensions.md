# River extensions integration

The river extensions add general prescribed discharge and external stage boundaries,
wind stress, and open or overbank lateral connections to the modular core.
The existing core science remains the default when the three routing switches are zero.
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
Only referenced input/wind_direction/ID.txt files are loaded. Direction is a meteorological
from bearing clockwise from north and is held at outer-interval start. Speed comes from
core's existing wind_speed field without changing ET handling. The scientific helper
returns a per-catchment momentum source -C*speed**2*cos(from-bearing), in m2/s2.
The inertial numerator receives dt_route times that source. Zero coefficients preserve
existing routing exactly.

## Connection contract

input/floodplain_connections.txt contains connection_id from to mode width_m distance_m
manning_n sill_elevation_m. Modes are open and overbank. Positive discharge is from to to;
reverse flow chooses the opposite donor. The donor must be wet above the sill; overbank
also requires its water depth to exceed bankfull. Per-connection CFL constraints augment
the existing timestep. The helper proposes discharges using prior accepted history.
Aggregate donor acceptance and neighbor sums belong to the integration layer.

hotstart/connection_state_DATE.txt stores connection ID and real64 discharge. Restart
requires an exact matching ID set; old main restart bytes remain unchanged when disabled.
The integration wiring calls state IO alongside existing restart lifecycle calls.

## Verification

The baseline foundation passes GNU compilation, formatting, architecture, four science
contracts, the regression harness, and both Magdalena cases. New focused tests cover
boundary timing and volume, strict input failures, wind projection, persistent face flow,
closed-domain exchange, shortage accounting, restart and the combined coordinator.
Features disabled retain paired same-compiler baseline records. Supported compilers are
validated where available and exact environments are recorded with final results.
