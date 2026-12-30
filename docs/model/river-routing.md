# River routing overview

After the three terrestrial linear reservoirs produce lateral inflow, MGB
routes water along the explicit river network. The global `routing_mode` in
`config.nml` currently replaces the per-catchment routing values read from
`mini.gtp`, so one run uses either Muskingum-Cunge everywhere or local-inertial
routing everywhere.

Muskingum-Cunge is a hydrological approximation for downstream propagation.
The local-inertial solver retains pressure, gravity, friction, and local
acceleration from the Saint-Venant equations and can represent floodplain
storage and backwater flow. The formulations follow Fread (1993), Bates et al.
(2010), Fan et al. (2014), and related MGB work listed in
[References](references.md).

## Routing methods

| Behavior | Muskingum-Cunge | Local-inertial |
| --- | --- | --- |
| Configuration | `routing_mode=0` | `routing_mode=1` |
| Representation | Hydrological reach routing | Local-inertial momentum and continuity |
| Internal timestep | `muskingum_substep_count` equal substeps; default 24 | Stability-controlled substeps |
| Discharge direction | Nonnegative downstream flow | Signed flow from water-surface gradients |
| Floodplain | No dynamic floodplain storage | Stage-area-volume storage with surface fluxes |
| Default initialization | Terrestrial baseflow propagated through the network | Reference discharge and geometry-derived depth and volume |

The complete numerical formulations and method-specific implementation
details are documented separately:

- [Muskingum-Cunge routing](muskingum-cunge-routing.md) describes reach
  subdivision, celerity, coefficients, substeps, and initialization.
- [Local-inertial routing](local-inertial-routing.md) describes the staggered
  solver, stability condition, floodplain continuity, stage-area-volume
  tables, initialization, and downstream boundaries.

## River observations and external forcing

The [worked configuration](river-example.md) follows two hourly intervals
from the namelist and station tables through the water ledgers and checkpoint.

Network inflow, downstream hydraulic conditions and local observations have
separate roles:

| Input or condition | Muskingum-Cunge | Local-inertial |
| --- | --- | --- |
| Ordinary river inflow | Routed upstream hydrographs and terrestrial flow | Upstream link flows and terrestrial flow in continuity |
| Downstream hydraulic condition | No external stage/discharge input | Global slope/bankfull default; optional outlet stage/discharge series |
| Local discharge observation | Signed artificial lateral correction; observed discharge is nonnegative | Signed artificial lateral correction; observed discharge can be signed |
| Local stage observation | Unsupported | Artificial lateral correction from storage relaxation |

The Muskingum-Cunge formulation calls its reach inflow an upstream boundary
hydrograph. The model constructs that hydrograph from the network and runoff;
the current input interface has no external upstream hydrograph table.
Its downstream discharge follows the recurrence, without a downstream head
or backwater calculation. The restriction on `boundaries.txt` belongs to the
current implementation; prescribed inflow is compatible with Muskingum-Cunge
routing in principle.

The [assimilation formulation](river-assimilation.md) defines feedback and its
water budget for both methods. At an inertial outlet, a
[downstream hydraulic boundary](river-boundaries.md) supplies an external head
or signed exchange. Boundary inputs accept instantaneous and interpolated series. Assimilation uses instantaneous observations with a station response factor. A constant hydraulic boundary uses two equal interpolated endpoints. Missing hydraulic
forcing selects the outlet fallback; missing observations retain the last
artificial lateral correction. Optional [wind stress](wind-stress.md) and
[lateral connections](lateral-connections.md) belong to inertial routing.

The [river input migration](../migration/overview.md#river-boundary-and-substitution-migration)
distinguishes the retained ordinary outlet behavior from the retired reservoir
release and storage-cap process.

## Common reference discharge

A reference discharge is derived from upstream drainage area $A_d$ in square
kilometres:

$$
Q_0=c_qA_d^{e_q},
$$

where $Q_0$ is in cubic metres per second. The routing settings
`reference_discharge_coefficient` ($c_q$, default 0.333) and
`reference_discharge_exponent` ($e_q$, default 0.7) define this law.
$A_d$ is total upstream drainage area including the current catchment.
The runner calculates this value after
`mini.gtp` is read; it is not itself an input column. Muskingum-Cunge uses
$Q_0$ to derive celerity and reach parameters, while local-inertial routing
also uses it to initialize discharge, depth, and volume. Muskingum-Cunge state
itself is initialized from the terrestrial flows.

## Connection to the model timestep

The catchment balance generates surface, subsurface, and groundwater
components. In Muskingum-Cunge mode, routing consumes those components before
the runner performs its common lateral-flow sum. In local-inertial mode, the
runner first stores that sum as catchment lateral inflow, which the inertial
continuity calculation consumes.

Both routing methods place routed discharge in the shared river state used by
the output preparation. Their location in the complete calculation sequence is
documented under
[Model processes and numerical assumptions](model-processes.md).
