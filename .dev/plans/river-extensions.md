# River extensions clean integration

PR #28 remains stacked on `refactor/modularity` (dependency PR #26). The correction
work starts at `5b3c9a7` on `feature/river-extensions`. It replaces the earlier
feature-dependent solver path; no legacy or compatibility algorithm remains.

## Ownership

`river_types` in `src/common/types/river.f90` owns the shared boundary, series,
wind and connection records. Boundary definitions/series are read-only during
advancement. Evaluated conditions are transient. `river_diagnostics` owns the
real64 requested, accepted and unmet boundary volumes plus forward/reverse accepted
channel and lateral volumes per outer interval. Accepted per-connection
Q in `river_state` is the authoritative connection history.

The shared river directory contains `channel_routing.f90`,
`boundary_conditions.f90` and `series.f90`. Methods reside in
`muskingum_cunge/routing.f90` and `inertial/routing.f90`; inertial owns its
wind, connection and acceptance helpers. `river_step` retains explicit numerical
phases and calls facade operations. The architecture checker rejects cross-method
imports, shared-module imports of concrete methods, and facade imports of
inertial implementation helpers. All file operations remain under `io/`.

## Physical and input contract

`boundaries_enabled` enables the same `boundaries.txt`/`boundary_series/<id>.txt`
format for both methods. Inertial accepts signed discharge and external outlet
stage. MC accepts nonnegative discharge and rejects stage/negative definitions
at initialization. Each outgoing connection accepts one condition, and internal
receivers belong to the same active routing domain. Other tributaries remain
additive. Prescribed catchments continue all land calculations.

Modes are constant, instantaneous and discharge-only interval_mean. Series have
exactly `year month day hour value`, finite increasing timestamps and full closing
coverage. Shared science exposes physical point samples and exact integrals.
Wind remains sparse, uses existing speed and outer-start direction, and loads no
direction for zero coefficients. Explicit open/overbank connection geometry retains its input columns. The
versioned ID-keyed restart binds each accepted flow to its ordered geometry.

Old reservoir/substitution science, I/O and land masks are removed. All retired
reservoir namelist keys fail with migration guidance even at disabled values;
tracked fixture configuration overrides omit them. Dormant pseudo-2D formulas,
geometry/options and active face history are removed. The existing main restart
face slot contains serialization-only zero values.

## Inertial integration

Wind preparation occurs once at outer-interval start. Every substep uses that held
source and one algorithm, including no optional inputs or zero wind: choose
channel/stage/connection timestep; evaluate
conditions; propose channel and lateral flows; jointly accept donor withdrawals;
update continuity once with accepted transfers. Reverse flow uses its actual
donor. Internal transfers debit/credit equal volumes. Incoming transfers become
available after the explicit substep and cannot create circular donor credit.

Available water is stored volume plus local runoff and net vertical sources.
Material vertical deficits are diagnosed before transfer acceptance, including
zero outgoing candidates. Material negative continuity storage aborts. Only
128-epsilon residuals at the current storage/flux scale may be zeroed. Land and
floodplain vertical-flux science is unchanged.

## MC integration and numerical corrections

Exact requested integrals and water-constrained accepted volumes are separate
from endpoint Q. Each segment sends a controlled accepted mean into both receiver
traces; natural tributaries contribute their adjacent nodes. Traces are contiguous
in `(segment,catchment)` order on both compilers. Component stores own water,
receive assigned upstream/local volumes after actual bounded evaporation, and
lose exactly the accepted outgoing volume. Component debits are proportional.

Reported controlled Q and last-face history use the segment-end point sample times
its acceptance fraction; a zero-volume request uses fraction one. A knot at the
end can therefore change the endpoint without changing the preceding transfer.
Interior discharge/routing history is retained without a second water debit.
Cold start preserves natural Q and seeds steady component storage from `K*N*Q`;
an oversized boundary request creates no initial water. Initial component
proportions include upstream and local runoff.

The first-reach recurrence includes `2*K*X*(stored_upstream-left_trace)/D` when
traces jump, where `D=2*K*(1-X)+dt`. The stored upstream endpoint includes bounded
evaporation. K is constrained to `dt/(2*(1-X)) <= K <= dt/(2*X)` after the existing
X rules, giving finite nonnegative coefficients with unit sum. This changes
effective transit behavior. Material negative Q aborts; no node clipping hides it.
Near-dry Manning inversion uses real64 logarithms to avoid a zero computed area.

Natural component totals are checked against `sum(K*(X*Qin+(1-X)*Qout))` each
segment. Reconciliation is limited to `128*epsilon*max(1 m3, pre-transfer component
magnitude, assigned inflow m3)`; larger discrepancies abort. Controlled stores
are never replaced from unconstrained reach histories.

## Restart contract

`hotstart_io` writes/reads required `muskingum_state_DATE.txt` companions containing
exact real64 component stores, current Qin/Qout/local Q and complete reach profile.
The versioned format verifies catchment order/count, topology, method, reach count,
routing timestep, celerity, reference Q and channel geometry. Strict numeric records
reject nonfinite, malformed, null, slash/repetition and trailing-field input.
Missing or incompatible companions abort. Main binary layouts are preserved, and
the exact companion replaces their rounded MC values. Connection history uses the required `MGB_CONNECTION_STATE_V1`
ID-keyed companion. Each record binds accepted Q to ordered endpoints, mode,
width, distance, Manning roughness and sill elevation with exact real64 identity.
Whole records may be reordered; changed geometry, unsupported versions, missing,
duplicate or unknown IDs, malformed or overlong records and nonfinite values abort. Full land/ET restart equivalence remains deferred.

## Validation and outstanding scientific review

Current test development focuses on architecture enforcement and regression
checks. The registered suite retains eight upstream tests from
`refactor/modularity`, with the retired reservoir test removed. Branch-specific
feature and checkpoint-rejection suites have been removed. The local RS runner
remains available through an explicitly built driver.

The [integrated flux and local RS regression increment](river-flux-rs-regression.md)
adds internal accepted directional volumes and a local RS-derived routing suite
with production hotstart coverage. Public products and regional release/CI
promotion remain deferred. Its full coupled RS diagnostic retains the inherited failures;
issues #30, #31 and #32 track water-HRU handling, initialization and vertical
exchange. Whole-model restart equivalence remains under separate assessment.

The [validation report](river-extensions-validation.md) records commands, numerical
balances and output drift. GNU Release, ifx Release and trapped GNU Debug complete
both full Magdalena simulations. The inertial comparison passes. The old MC
comparison remains visibly failing: maximum discharge drift 56.685546875 m3/s,
p99 16.053603515625 m3/s and 146444 values outside unchanged tolerance. Runoff and
terrestrial TWS remain exact. No fixture data or tolerance was refreshed. New MC
reference outputs require explicit scientific review before merge.

The active fixture is published Magdalena v2. The
[release assessment](../pr/fixture-release-assessment.md#magdalena-v3) proposes
Magdalena v3 for the corrected MC reference while preserving the v2 inputs and
existing tolerances.

Earlier contracts supplied negative-outlet and dry-velocity evidence for issues
#19 and #20. Those standalone suites have been removed. Initial
flooded-area behavior, land/floodplain vertical fluxes, ET restart omissions,
channel-width averaging and stage-area-volume defects remain separate issues.
Windows was unavailable during this validation.
