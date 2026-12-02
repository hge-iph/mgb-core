# Prescribed river boundaries

Prescribed boundaries control one outgoing river connection in either routing
method. `boundaries_enabled=1` enables their shared input format. Each target
belongs to the active domain and accepts one condition. Inertial supports signed
discharge and external stage; MC supports nonnegative discharge. Initialization
rejects MC stage and negative-discharge definitions or series. Input layouts and
output records are defined in the [I/O reference](../architecture/io-reference.md).

## Discharge and external stage

A discharge boundary prescribes signed flow through the target catchment's
outgoing connection, in cubic metres per second. Positive flow follows the
network downstream. Negative flow reverses that transfer; at an external
outlet it represents inflow from outside the modeled domain. Zero is a valid
prescribed discharge. An internal connection requires both catchments to
belong to the same active routing method.

A stage boundary supplies the external downstream water-surface elevation,
in metres in the river geometry's elevation datum. It applies only at an
external outlet. The momentum equation uses this downstream level to compute
flow, including backwater or reverse flow. The catchment's own stage and
storage continue to evolve through the
[local-inertial continuity calculation](local-inertial-routing.md).

Boundary forcing replaces the retired reservoir-specific prescribed-release
path. It introduces no storage reset, automatic bankfull storage cap, or
lake geometry adjustment. Rating curves and reservoir operating rules remain
outside this boundary formulation.

## Time interpretation and coverage

Discharge supports `constant`, `instantaneous`, and `interval_mean` modes.
Stage supports `constant` and `instantaneous` modes. Instantaneous values are
interpolated linearly between timestamps. An interval-mean discharge value at
$t_i$ applies over $[t_i,t_{i+1})$; the next value takes effect at $t_{i+1}$.

For a hydraulic substep from $t_a$ to $t_b$, the requested discharge is

$$
Q_{\mathrm{requested}}=
\frac{1}{t_b-t_a}\int_{t_a}^{t_b}Q_{\mathrm{prescribed}}(t)\,dt.
$$

The integration crosses every series knot within the substep. Uneven
stability-controlled substeps therefore preserve the requested volume of the
prescribed series. Stage is evaluated at the start of each hydraulic substep.
External stage also contributes to the hydraulic stability timestep.

Each referenced series has its own file under `input/boundary_series/`.
Every data record contains exactly five columns: `year month day hour value`.
Timestamps use whole hours, increase strictly, and carry finite values.
Minute columns, validity columns, and missing-value sentinels are unsupported.
Zero is valid in both methods. Negative discharge retains its reverse-flow meaning in inertial routing.

Coverage begins at or before simulation start and includes a closing sample
through all intervals actually advanced: `timestep_count * model_timestep`
seconds after simulation start. The configured `simulation_end` labels the
final outer timestep, whose interval still advances by `model_timestep`.
For example, a run from 00:00 through 01:00 with an hourly model timestep
advances two intervals and requires coverage through 02:00. The final sample
closes coverage; an interval-mean value attached to that final timestamp has
no interval within the covered run.

## Accepted transfers and shortage diagnostics

The requested discharge enters the current hydraulic substep before
continuity updates storage. Ordinary channel transfers and lateral
connections share the donor's available water. When their aggregate
withdrawal exceeds that water, one proportional factor reduces all outgoing
transfers from the donor. Available water includes local runoff and net
vertical fluxes during the substep; incoming network transfers become
available after the explicit substep. External inflow draws on the external
boundary supply.

An accepted internal transfer leaves the donor and enters the receiver with
the same signed volume. The boundary request can therefore exceed the
accepted transfer when donor water is limited.

`output/boundary_fluxes.txt` records diagnostics for each boundary and outer
model interval. Requested and accepted volumes are signed cubic metres.
Unmet volume sums `abs(requested_discharge - accepted_discharge) * substep_duration`
over the substeps, so flow reversals do not cancel shortages. For stage
boundaries, requested volume accumulates the unconstrained momentum candidate before donor
limiting; accepted volume denotes the resulting transfer. The diagnostic
record layouts are listed in the [I/O reference](../architecture/io-reference.md).

The discharge output depends on the routing method. MC reports Q at the final
segment endpoint; inertial routing reports the accepted mean Q of the last
hydraulic substep. Neither is the mean over the outer model interval. Boundary
volume diagnostics integrate every segment or substep in that interval.

## Muskingum-Cunge transfer contract

MC integrates requested discharge exactly over each routing segment, including knots
inside the segment. A prescribed contribution enters both downstream segment traces as
its accepted volume divided by segment duration. Independent tributaries remain additive.
The receiving recurrence uses these traces to preserve assigned inflow volume at jumps.

MC component routing stores own donor water. Each segment adds its assigned upstream and
local component volumes after actual bounded upstream evaporation, accepts at most the
available stock, and debits the accepted transfer proportionally. Requested, accepted and
unmet diagnostics use these volumes. A zero release retains water in the donor store.
Cold start uses the natural network state; a large request does not create initial water.

Reported outgoing Q and the outgoing-face endpoint history use the prescribed point
sample at segment end multiplied by the segment acceptance fraction. They describe an
endpoint and can differ from the accepted segment mean. For a zero-volume segment the
fraction is one; a knot at its endpoint can change the point sample without transferring
water in the preceding interval. Interior reach history advances through the natural
recurrence, with the controlled last-face endpoint replaced once. Component stores are
debited only by accepted volume; interior discharge/routing history has no second water debit.
The [MC formulation](muskingum-cunge-routing.md) defines storage and restart handling.
