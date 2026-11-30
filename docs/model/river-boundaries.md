# Prescribed river boundaries

Prescribed boundaries control an outgoing river connection in local-inertial
routing. The `boundaries_enabled=1` routing option enables them and requires
`routing_mode=1`. The default is disabled. Each target belongs to an active
inertial catchment, and each outgoing connection accepts one boundary
condition. Input layouts, configuration keys, and output records are defined
in the [I/O reference](../architecture/io-reference.md).

## Discharge and external stage

A discharge boundary prescribes signed flow through the target catchment's
outgoing connection, in cubic metres per second. Positive flow follows the
network downstream. Negative flow reverses that transfer; at an external
outlet it represents inflow from outside the modeled domain. Zero is a valid
prescribed discharge. An internal connection requires both catchments to
belong to the active inertial domain.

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
Zero and negative discharge values retain their physical meanings.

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
boundaries, requested volume denotes the hydraulic candidate before donor
limiting; accepted volume denotes the resulting transfer. The diagnostic
record layouts are listed in the [I/O reference](../architecture/io-reference.md).
