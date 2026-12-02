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

Boundary forcing replaces the reservoir-specific input and release interface.
Prescribed discharge retains the legacy release behavior: it overrides the
momentum result, including its Froude limit, and remains exact when simulated
water is insufficient. Continuity clips negative storage to zero and caps
storage at the bankfull table volume at discharge-controlled catchments.
These corrections can add or remove water implicitly. The cap applies to the
target catchment for signed as well as nonnegative prescriptions. External
stage conditions retain the ordinary storage calculation and zero clipping.
Rating-curve stage resets, reservoir geometry changes and operating rules
remain outside this interface. Catchments continue their land calculations.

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

## Enforced transfers and diagnostics

The requested discharge becomes the outgoing connection flow directly. The same
signed internal transfer leaves one catchment and enters its neighbor. Reverse
flow uses the same connection with the opposite sign. External inflow enters
through the prescribed outlet connection.

`output/boundary_fluxes.txt` records signed requested and accepted cubic metres
for every outer interval. Both volumes agree for discharge prescriptions, and
unmet volume is zero. Stage boundaries record the momentum-derived transfer.
These diagnostics describe transfers; the legacy storage clips and caps are
implicit corrections and are excluded from those records.

Inertial discharge output represents the mean over the final hydraulic
substep. Boundary diagnostics integrate every hydraulic substep. Neither
the final substep value nor an MC endpoint is the outer-interval mean.

## Muskingum-Cunge prescription

MC retains the upstream coefficient rules, reach recurrence, nonnegative-flow
clipping, component bookkeeping and binary restart payloads. A prescribed
outgoing discharge replaces the natural outlet result after its reach solve.
The natural interior reach history continues to evolve.

For each MC substep, the controlled outlet supplies its exact prescribed
mean to both ends of that interval in the receiving recurrence. Separate left
values represent discontinuous intervals without replacing other tributary
contributions. The shared series integral handles every crossed knot.
Reported outgoing Q is the prescribed point value at the outer interval end.
The release remains exact independently of the legacy component water stores.
The method therefore retains its original component clipping rather than
imposing the branch's former conservative storage reconciliation.
