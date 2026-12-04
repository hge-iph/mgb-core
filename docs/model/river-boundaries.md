# River boundaries and observation assimilation

An observation site adds or withdraws water in its catchment through an artificial lateral
flow. Positive corrections add water. The river solver computes outgoing discharge and
propagates the hydraulic response through the network. Each active catchment accepts
one observation type. Enable the sites with `boundaries_enabled=1`. The
[I/O reference](../architecture/io-reference.md) gives the record layout and units.

The global `&routing` defaults are:

```fortran
assimilation_timescale_fraction = 0.2
assimilation_min_consecutive_observations = 3
```

The response time is $\tau=f\,\Delta t_{model}$, where the configured fraction
is $f$ and the outer model timestep is in seconds. The default hourly response
time is 720 seconds. A site's explicit `timescale_seconds` overrides this
default. These controls apply to local assimilation; downstream hydraulic
conditions use their own time series and fallback rules.

## Discharge

Both routing methods use an integral controller with optional proportional feedback. For substep duration $\Delta t$,
site response time $\tau$, observed mean outgoing discharge $Q_o$, simulated
outgoing discharge $Q_s$, and previously applied lateral flow $L$, the request is

$$
L_{req}=L+\min(1,\Delta t/\tau)(Q_o-Q_s).
$$

The optional per-site proportional gain $K_p$ defaults to four. A supplied zero
selects the integral-only update. For a positive gain, the controller also responds to the change
in discharge residual $e=Q_o-Q_s$ since the preceding observed substep:

$$
L_{req}=L+\min(1,\Delta t/\tau)e+K_p(e-e_{prev}).
$$

The dimensionless gain applies to discharge observations. A fresh controller
starts with $e_{prev}=0$. An observed substep saves the current residual for the
next update. Each site has its own gain and residual history. The timescale $\tau$
continues to control integral response; 3,600 seconds represents one hour.
Gains require assessment against tracking error, oscillation and performance
during observation gaps. The hydraulic response still determines outgoing flow.

The request has no amplitude ceiling. Available water bounds the accepted
withdrawal so that continuity keeps storage nonnegative. With an observation,
the next substep starts from the accepted flow. Cold starts initialize the
controller at zero. A discharge residual can persist while local hydraulics
respond to the storage correction.

Inertial routing uses the momentum-derived flow for the current substep,
including wind and the Froude limiter. Continuity applies the correction to
the local storage available after channel, neighbor and vertical fluxes and
ordinary dry-cell clipping. The storage can rise above bankfull. Observed
discharge can be signed, with positive values in the downstream direction.

Muskingum–Cunge uses the most recent routed outlet flow and adds the correction
to lateral inflow at the entrance to the reach. Each substep holds the correction
at both ends of its input interval. The available endpoint inflows after evaporation limit
withdrawals. Direct-routing headwaters pass the corrected inflow downstream in
that substep. Routed reaches use their ordinary recurrence. Discharge observations
for this method must be nonnegative. Terrestrial runoff outputs retain their
physical meaning.

## Local water level

Any inertial catchment can use a stage observation in the geometry's elevation
datum. The stage–volume table gives the target storage $V_o$. Levels at or below
the bed give zero storage. Above the table, storage increases at the final
tabulated area. With freely routed storage $V_f$ after ordinary fluxes, the
applied lateral volume is

$$
\Delta V=\frac{\Delta t}{\tau+\Delta t}(V_o-V_f).
$$

The lateral flow is $\Delta V/\Delta t$. The site retains this estimate for gaps and restarts. Each update moves storage toward
the observation by a bounded fraction. For example, when the response time
equals the hydraulic substep, half of the storage residual is applied.
For a constant target and steady net physical inflow $D$, the post-update
equilibrium is $V=V_o+\tau D$. A continuing water imbalance therefore requires
a storage residual to sustain its compensating lateral flow. For local
storage derivative $A=dV/dH$, the corresponding level bias is approximately
$\tau D/A$. The discharge gain $K_p$ applies to discharge observations;
the existing response time $\tau$ controls this level-relaxation bias.

An isolated instantaneous level can revise the lateral flow that subsequent
missing hours retain. A later reading can change that flow again, producing
pulses as observation availability changes. Input cadence and datum alignment
form part of an assimilation assessment alongside the hydraulic response.
At an outlet a 20 m observation with the role `prescription` targets the local cell
elevation. The downstream hydraulic condition still supplies the momentum boundary.

## Sampling, gaps and continuity across restarts

An `instantaneous` sample applies throughout the model timestep beginning at
its timestamp. An omitted row, a timestamp-only row or case-insensitive `NA`
makes that observation unavailable. An update requires the configured number
of consecutive samples spaced by the outer model timestep. The default is
three; one permits each available sample. Zero counts as available. Routing
substeps share one count for the outer timestep. Supplied pre-start samples can
qualify the initial window.

During a gap or incomplete window, the controller keeps its last
estimate and continues applying that signed lateral flow through continuity.
The estimate and proportional residual history stay fixed until a complete
window permits another update. Water availability
can reduce an actual withdrawal during the gap. The unmet volume is recorded
and the held estimate remains available when water returns. Zero is a valid
observation. A site with no observation history starts with zero correction.

An `interpolated` series joins consecutive valid samples linearly across missing
records. This deliberately continuous target bypasses the instantaneous-sample
gate. Discharge uses the integrated mean over each routing substep and stage
uses its starting value. At least two valid samples must span the entire run,
including the end of the final advanced interval. Two equal endpoint values
represent a constant target.

The optional site timescale is in seconds and defaults to the global fraction
times the outer model timestep.
A timestamped hot-start companion restores the retained lateral estimate for
both discharge and stage observations, keyed by site ID and catchment. Discharge
sites also save their preceding residual. The versioned companion stores the
observation count and absolute last-sample time. A restart continues a valid
sequence even when its input file contains only new observations. Earlier
companions restore flow and optional proportional history with an empty window;
provided pre-start samples can reconstruct it.
A missing companion or newly introduced site starts with zero correction and
zero residual history.
The former maximum-flow field is retired and produces an input error so that
existing files can be migrated explicitly.


## Accounting

`output/boundary_fluxes.txt` sums raw requested, applied and unmet lateral
volumes for each site and outer timestep. Unmet is signed requested minus
applied. Gross additions and withdrawals are both nonnegative, and their
difference is the applied signed volume. These terms enter the local water
budget alongside physical fluxes. Channel transfer and ordinary dry-cell
clipping are separate quantities.


## Downstream hydraulic conditions

At an inertial outlet, a downstream stage series sets the external water surface
in the momentum calculation. A steady external stage allows the simulated cell
level to vary with the hydraulic gradient. A downstream discharge series supplies
the signed outlet flux. Positive discharge leaves the basin and negative discharge
enters it. Stored water and local sources constrain competing withdrawals.

Each outlet uses its configured bankfull elevation or surface slope during
missing instantaneous intervals. The other outlets keep their own hydraulic
conditions. Local observations and downstream conditions can coexist at one
outlet. Their separate IDs identify artificial water in `boundary_fluxes.txt`
and boundary exchange in `outlet_fluxes.txt`.


## Routing restrictions

Available-water constraints follow continuity. A withdrawal can spend the water
present after the ordinary fluxes of its routing method. Lateral connections
share donor availability with the outgoing channel transfers.

The Courant calculation selects the hydraulic timestep from reach and connection
lengths and water depth. The inherited main-channel Froude restriction caps
flow at $|Q|=B\sqrt{g}h^{3/2}$ and therefore imposes subcritical flow. It is a
modelling assumption in the inherited momentum calculation. Its scientific
impact is assessed independently of observation correction amplitudes.

The integral gain $\min(1,\Delta t/\tau)$ is the existing controller update
rule. It bounds the fractional update when the requested response time is
shorter than a routing substep. Muskingum–Cunge retains its inherited recurrence
coefficient restrictions and nonnegative-discharge convention.
