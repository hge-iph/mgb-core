# Downstream hydraulic boundaries

At an active local-inertial outlet, the river can exchange water with a receiving body. An external water level represents a lake, tide or other known downstream head. A discharge boundary represents a known flow across the edge of the model. Each outlet accepts one condition. The setting `boundaries_enabled=1` loads the definitions from `input/boundaries.txt` and their series from `input/boundary_series/`.

## Routing support and outlet selection

Configured hydraulic conditions require `routing_mode=1`. Muskingum-Cunge
retains its network-derived upstream inflow and outgoing-discharge recurrence;
it has no downstream hydraulic-condition input. Local discharge assimilation
is available in both methods, as shown in the
[routing capability table](river-routing.md#river-observations-and-external-forcing).

An eligible outlet is an active catchment whose effective downstream index is
negative after routing preparation. Preparation preserves network outlets and
also sets the active catchment with the greatest drainage area to an outlet.
A row refers to that prepared topology; it does not terminate an interior
river link. Inactive catchments and Muskingum-Cunge catchments are rejected.
An empty enabled table defines no overrides.

The ordinary global outlet condition remains active when
`boundaries_enabled=0`. This switch controls per-outlet definitions, rather
than the existence of the model's downstream condition. The
[migration reference](../migration/overview.md#river-boundary-and-substitution-migration)
records which earlier outlet and reservoir behaviors it preserves or replaces.

## Stage and discharge

A **stage** series supplies downstream water-surface elevation in the same vertical datum as the channel geometry. The solver evaluates it at the start of each hydraulic substep and uses the difference between the upstream and downstream water surfaces in the momentum equation. Even a constant external stage allows the upstream water level and discharge to vary. The underlying local-inertial formulation relates acceleration to the water-surface gradient and friction. [Bates, Horritt and Fewtrell (2010)](https://research-information.bris.ac.uk/en/publications/a-simple-inertial-formulation-of-the-shallow-water-equations-for-/)

For outlet-cell surface $H_i$, bed elevation $z_i$ and reach length $\ell_i$ in metres, an external stage $H_b(t)$ supplies

$$
S_y=\frac{H_b(t)-H_i}{\ell_i},\qquad
h_f=\max\left(\max(H_i,H_b(t))-z_i,0\right).
$$

These values enter the [ordinary momentum update](local-inertial-routing.md#staggered-numerical-scheme). The local cell retains its evolving storage and water surface.

A **discharge** series supplies the mean signed outlet flow over the hydraulic substep. Positive flow exports water and negative flow imports water. An export shares the donor cell's available water with competing transfers. The accepted volume enters continuity. At the same outlet, a [local gauge observation](river-assimilation.md) can independently correct storage through an artificial lateral flow.

For substep duration $h$, the prescribed exchange request is

$$
\Delta V_{req}=\int_t^{t+h}Q_b(\xi)\,d\xi.
$$

The available-water calculation determines the accepted exchange. Prescribed
discharge replaces the outlet's momentum-derived flow request; export can
still be reduced by insufficient donor water. Stage forcing instead enters
the momentum calculation through its external head. Physical boundary exchange
and artificial assimilation water occupy independent ledgers. A stage of
20 m here fixes the external head at 20 m; a local 20 m observation belongs in
`assimilation.txt` and relaxes the cell's storage toward that level.

## Sampling and fallback

An instantaneous value applies throughout the outer timestep beginning at its timestamp. Each available value takes effect immediately. During a missing interval the outlet uses its configured fallback. An interpolated series joins valid samples linearly and covers the entire advanced period. Two equal endpoints specify a constant.

A bankfull fallback fixes external elevation at the outlet bed plus bankfull
depth plus a signed offset in metres. A slope fallback projects bed and water
surface downstream using a positive slope in m/km and the reach length. A
fallback-only definition applies throughout the run. Without an outlet
override, the solver uses `downstream_boundary_slope` and a zero offset.
The inherited numerical cutoff selects bankfull elevation for a converted
slope at or below $10^{-12}$ m/m, including zero and negative values.
Greater slopes use the projection. The per-outlet `slope` input requires a
positive value; its converted value uses the same cutoff.

For bankfull depth $d_{bf}$ and signed offset $\delta$, the fallback external head is $H_b=z_i+d_{bf}+\delta$. For a slope $s_b$ converted to m/m, the fallback uses $z_b=z_i-s_b\ell_i$ and $H_b=H_i-s_b\ell_i$. Thus the slope fallback follows the cell surface with a specified gradient, while the bankfull fallback supplies a fixed external head.

The [I/O reference](../architecture/io-reference.md#river-extension-text-conventions)
defines whole-hour timestamps, timestep alignment and final-interval coverage.
Hydraulic series take effect immediately; missing instantaneous intervals use their configured fallback.

## Boundary depth and numerical timestep

Configured stage and bankfull heads also enter the
[CFL depth calculation](local-inertial-routing.md#stability-controlled-timestep).
The inherited unconfigured outlet uses local cell depth alone. Consequently,
an explicit `bankfull 0` definition can change substeps and numerical results
relative to the ordinary zero-slope outlet despite supplying the same head.
A comparison of the two forms records this discretization difference as well
as their physical condition. The slope forms also retain different input
precision in the global and per-outlet readers, as recorded in the
[I/O reference](../architecture/io-reference.md#downstream-hydraulic-inputs).

## Exchange across the model boundary

For every configured outlet, `output/boundary_fluxes.txt` sums the substep volumes over each outer interval. Accepted exchange equals gross export minus gross import. For prescribed discharge, requested exchange is the integral of the supplied hydrograph and signed unmet exchange is requested minus accepted. For a stage or fallback condition, routing determines the exchange and the ledger records that same volume as requested and accepted. The [I/O reference](../architecture/io-reference.md) gives the record layouts and units.

## Linear outlet rating

A `linear_rating` downstream condition specifies an algebraic outlet law:

```text
rio_grande 8529 downstream linear_rating 20000 20.75
```

At every hydraulic substep, the solver evaluates $Q=\max[C(H-H_0),0]$ from the current outlet elevation $H$. The coefficient $C$ has units m²/s; $H_0$ is an elevation in metres in the geometry datum. The example matches the native RS outlet law with $C=20000$ and $H_0=20.75$ m. The catchment ID remains ordinary input data.

This condition prescribes the requested outlet discharge directly. Shared channel and lateral-transfer limits bound its accepted export by available water. The boundary ledger records requested, accepted and unmet volume. Its timestep calculation uses the current local depth. An algebraic rating has no time series or fallback.
