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

Discharge and stage support two modes.

| Mode | Time interpretation |
| --- | --- |
| `instantaneous` | A valid sample applies throughout the model timestep beginning at its timestamp. A missing sample leaves that timestep freely routed. |
| `interpolated` | Valid samples define a continuous piecewise-linear series. Missing samples are skipped and the surrounding valid values are joined. |

Instantaneous timestamps align with model timestep starts, including when a run
resumes from a hot start. A valid sample remains fixed during all routing
substeps of that timestep. Missing rows, timestamp-only rows with a blank value,
and case-insensitive `NA` values all represent missing samples. An empty
instantaneous series leaves the connection freely routed throughout the run.
Zero explicitly prescribes zero flow. Negative discharge retains its reverse-flow
meaning in inertial routing.

An inactive discharge timestep uses ordinary momentum and continuity, including
the ordinary storage calculation without the prescribed-discharge bankfull cap.
An inactive stage timestep uses the ordinary external downstream boundary rule.
Boundary diagnostics record zero requested and accepted volume during inactive
timesteps.

For an interpolated discharge, the requested mean over a hydraulic substep from
$t_a$ to $t_b$ is

$$
Q_{\mathrm{requested}}=
\frac{1}{t_b-t_a}\int_{t_a}^{t_b}Q_{\mathrm{prescribed}}(t)\,dt.
$$

Integration crosses every series knot, preserving prescribed volume with uneven
routing substeps. Interpolated stage is evaluated at each substep start and
contributes to the hydraulic stability timestep. Two equal valid samples at the
start and closing time prescribe a constant value.

Each series is stored under `input/boundary_series/`. Records contain
`year month day hour value`, or only the four timestamp fields for a blank
value. Timestamps use whole hours and increase strictly, including records with
missing values. Numeric values are finite.

Interpolated series require at least two valid samples, beginning at or before
simulation start and closing through every advanced interval. The configured
`simulation_end` labels the final outer timestep, which advances another
`model_timestep`. An hourly run labeled 00:00 through 01:00 therefore requires
closing coverage through 02:00. Instantaneous series can cover any subset of
timesteps.

The earlier `constant` and `interval_mean` boundary mode names are retired.
A former constant becomes two equal values in an `interpolated` series.
Earlier `instantaneous` series with linear interpolation use the
`interpolated` name. Earlier interval means map to `instantaneous` records
at each model timestep start.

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
Reported outgoing Q is the prescribed value for an instantaneous timestep, or the interpolated point value at the outer interval end.
The release remains exact independently of the legacy component water stores.
The method therefore retains its original component clipping rather than
imposing the branch's former conservative storage reconciliation.
