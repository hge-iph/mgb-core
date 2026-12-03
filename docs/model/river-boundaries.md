# River boundaries and observation assimilation

An observation site adds or withdraws water in its catchment through an artificial lateral
flow. Positive corrections add water. The river solver computes outgoing discharge and
propagates the hydraulic response through the network. Each active catchment accepts
one observation type. Enable the sites with `boundaries_enabled=1`. The
[I/O reference](../architecture/io-reference.md) gives the record layout and units.

## Discharge

Both routing methods use an integral controller. For substep duration $\Delta t$,
site response time $\tau$, observed mean outgoing discharge $Q_o$, simulated
outgoing discharge $Q_s$, and previously applied lateral flow $L$, the request is

$$
L_{req}=L+\min(1,\Delta t/\tau)(Q_o-Q_s).
$$

The site flow limit bounds the request in both directions. Available water
further limits withdrawals. The next substep starts with the applied flow.
A residual can persist when the local hydraulics respond slowly or the site
reaches a limit. Cold starts initialize the controller at zero.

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

The lateral flow is $\Delta V/\Delta t$. Each update moves storage toward
the observation by a bounded fraction. For example, when the response time
equals the hydraulic substep, half of the storage residual is applied.
At an outlet a 20 m observation with the role `prescription` targets the local cell
elevation. The downstream hydraulic condition still supplies the momentum boundary.

## Sampling, gaps and continuity across restarts

An `instantaneous` sample applies throughout the model timestep beginning at
its timestamp. An omitted row, a timestamp-only row or case-insensitive `NA`
makes that timestep inactive. A gap applies zero assimilation flow and resets
the discharge controller. Zero is a valid observation. An empty instantaneous
series leaves the site freely routed.

An `interpolated` series joins consecutive valid samples linearly across missing
records. Discharge uses the integrated mean over each routing substep and stage
uses its starting value. At least two valid samples must span the entire run,
including the end of the final advanced interval. Two equal endpoint values
represent a constant target.

The optional timescale is in seconds and defaults to one model timestep. The
optional discharge flow limit is in m³/s and defaults to the larger magnitude
of the site reference discharge and the largest valid observation in the input
series. Providing the same series or an explicit common limit keeps this
parameter consistent across restart segments. A timestamped hot-start companion
restores the applied flow for matching discharge sites. Older checkpoints and
newly introduced sites start with zero correction.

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
