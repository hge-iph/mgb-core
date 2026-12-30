# Local-inertial routing

Local-inertial routing is the hydrodynamic option used when `routing_mode=1`.
It represents signed river discharge, backwater effects, and dynamic channel
and floodplain storage. The [River routing overview](river-routing.md)
describes the common network context and reference discharge.

## Local-inertial basis

The one-dimensional Saint-Venant equations for cross-sectional area $A$,
discharge $Q$, lateral inflow per unit length $q_l$, water depth $h$, bed slope
$S_0$, and friction slope $S_f$ are

$$
\frac{\partial A}{\partial t}+\frac{\partial Q}{\partial x}=q_l,
$$

$$
\frac{\partial Q}{\partial t}
+\frac{\partial(Q^2/A)}{\partial x}
+gA\frac{\partial h}{\partial x}
=gAS_0-gAS_f.
$$

The local-inertial approximation omits the advective momentum term
$\partial(Q^2/A)/\partial x$ but retains local acceleration, the water-surface
gradient, and Manning friction. The channel is treated as rectangular, and
hydraulic radius is approximated by depth.

![Channel and floodplain geometry with bankfull depth, water depth, length, flooded area, infiltration, and evaporation](../assets/model/channel-floodplain-geometry.jpeg)

*Channel and floodplain geometry used by the local-inertial representation.
Adapted from Collischonn et al. (2020).*

## Staggered numerical scheme

Water depth $h_i$, bed elevation $z_i$, water-surface elevation
$y_i=z_i+h_i$, stored volume, and flooded area are associated with catchment
centers. Discharge is evaluated at the connection to the downstream catchment.

For an upstream catchment and its downstream neighbor, the effective flow
depth and water-surface slope are

$$
h_f=\max(y_{up},y_{down})-\max(z_{up},z_{down}),
$$

$$
S_y=-\frac{y_{up}-y_{down}}{\Delta x}.
$$

$h_f$ is constrained to be nonnegative. For internal connections, $\Delta x$
is the average of the two catchment lengths, and channel width $B_f$ is the
width of the upstream reach. This assigns each tributary its own width at a
junction. At the ordinary basin outlet, the upstream catchment length and width
are used.

Let $q^n=Q^n/B_f$ be discharge per unit width at the preceding inertial
substep. The update is

$$
q^{n+1}=\frac{q^n-g\Delta t_r h_fS_y}
{1+g\Delta t_r h_fn^2|q^n|/h_f^{10/3}},
\qquad Q^{n+1}=B_fq^{n+1}.
$$

Here $S_y$ is dimensionless, $q$ is in $\mathrm{m^2\,s^{-1}}$, $B_f$ and
$h_f$ are in metres, $\Delta t_r$ is in seconds, $n$ is the upstream
catchment's Manning roughness in $\mathrm{s\,m^{-1/3}}$, and $g$ is the
configured gravitational acceleration in $\mathrm{m\,s^{-2}}$.

When $h_f=0$, discharge is set to zero. The result is also limited to the
subcritical range

$$
-B_fh_f^{3/2}\sqrt{9.81}\leq Q^{n+1}\leq B_fh_f^{3/2}\sqrt{9.81}.
$$

This limiter is part of the current solver in addition to the basic
local-inertial equation.

## Stability-controlled timestep

The explicit solver selects a candidate timestep independently for each
enabled catchment:

$$
\Delta t_i=\alpha\frac{1000L_i}{\sqrt{g\max(h_{eff,i},0.001)}},
$$

where $L_i$ is in kilometres, $h_{eff,i}$ is in metres, and $\alpha$ is the
configured Courant factor. Ordinary cells and outlets without an explicit
boundary definition use their local water depth, $h_{eff,i}=h_i$.
Configured outlets use:

- $\max(h_i,H_b-z_i)$ for an available stage boundary;
- $\max(h_i,d_{bf,i}+\delta_i)$ otherwise when their fallback selects bankfull
  external head; and
- $h_i$ for a slope fallback above the bankfull cutoff.

Here $z_i$ is bed elevation, $d_{bf,i}$ is bankfull depth and $\delta_i$ is
the bankfull offset. The routing timestep is

$$
\Delta t_r=\min\left(\Delta t_{model},\min_i\Delta t_i\right),
$$

then shortened on the final substep so the sum of routing intervals equals
the meteorological timestep exactly. The current code therefore takes the
minimum of catchment-specific length/depth criteria.

Including an explicitly configured external head can shorten the common
timestep. In particular, a `bankfull 0` record can select different substeps
from the inherited unconfigured zero-slope default even though both supply
the same head. Physical-head equivalence therefore does not guarantee
byte-identical trajectories after adding an explicit record. The unconfigured
path retains its inherited timestep rule. A shortened common timestep applies
throughout the active river network. This distinction concerns numerical
discretization; it does not establish which trajectory is more accurate.
Enabled [lateral connections](lateral-connections.md) can further shorten the
substep through their own Courant constraint.

## Order of hydraulic updates

The model samples [wind speed and direction](wind-stress.md) once at the
start of the outer interval. During that interval the solver repeats the
following sequence until it has advanced the full model timestep.

```mermaid
flowchart TD
    A["Evaluate boundary depth and select the substep"] --> B["Propose channel and outlet flows"]
    B --> C["Propose lateral transfers and apply shared donor limits where enabled"]
    C --> D["Record physical exchange and update storage by continuity"]
    D --> E["Clip negative storage to zero"]
    E --> F["Apply local observation correction and record artificial water"]
    F --> G["Reconstruct stage, depth and flooded area"]
    G -->|Time remains| A
```

An external stage affects the momentum gradient. A prescribed outlet
discharge supplies an integrated transfer request. When lateral connections
or discharge boundaries activate the shared limiter, the solver scales
competing outgoing transfers using each donor's available water. With
connections disabled, this limit applies only at outlets with an active
discharge prescription. Incoming
routed transfers become available through continuity at the end of the
substep.

At a catchment with both an outlet and a gauge, the discharge controller
compares the observation with the accepted outlet flow. A stage controller
compares target storage with the volume left after physical exchanges.
The correction changes storage, so its hydraulic effect enters the next
substep through the reconstructed water surface. The physical transfer
already recorded for the current substep retains its accepted value.

## River and floodplain continuity

Let $V_i$ be channel-plus-floodplain water volume in cubic metres. Horizontal
flow into catchment $i$ combines upstream river discharge, catchment lateral
inflow $Q_{lat}$, outgoing discharge, and optional net face exchange:

$$
Q_{net}=\sum Q_{up}+Q_{lat}-Q_{out}+Q_{face}.
$$

Precipitation $P$, open-water evaporation $E_w$, and floodplain infiltration
$D_{inf,f}$ are depths in millimetres per meteorological timestep. $P$ is the
post-interception value retained from the last active HRU processed in the
catchment, which is the literal current implementation. Applied over flooded
area $A_f$ in square kilometres during one inertial substep, the volume update
is

$$
V_i'=V_i+\Delta t_rQ_{net}
-\left(E_w+D_{inf,f}-P\right)
\frac{\Delta t_r}{\Delta t_{model}}
\frac{10^6A_f}{1000}.
$$

Continuity clips negative volume to zero. An active observation then adds or
withdraws an estimated lateral volume. The factor $10^6/1000$ converts a
millimetre over a square kilometre to cubic metres. The resulting volume
determines stage and flooded area before the next hydraulic substep.
The accepted [lateral connection](lateral-connections.md) flows supply the
net neighbor exchange. The legacy face-discharge slot remains in the binary
restart layout; active connection momentum lives in the separate connection
state and its companion file.

## Stage-area-volume representation

Floodplain geometry is prepared from relative elevations and inundated areas,
commonly obtained with the Height Above Nearest Drainage (HAND) terrain
descriptor.

![Flow directions and drainage network used with a digital elevation model to derive a HAND grid](../assets/model/hand-construction.jpeg)

*Conceptual construction of a HAND grid from terrain and drainage directions.
Adapted from Collischonn et al. (2020) and Rennó et al. (2008).*

![Example catchment curves relating HAND elevation to inundated area and stored volume](../assets/model/stage-area-relationship.png)

*Example stage-area and stage-volume information for one catchment. Adapted
from Collischonn et al. (2020).*

At runtime, the first table interval represents the rectangular channel from
its bed to bankfull depth. Floodplain volumes are then integrated from the
input area/elevation points with the trapezoidal rule. Between tabulated
volumes, both stage and flooded area are linearly interpolated in volume space.

Above the final table volume, flooded area is held at its last value and stage
increases as

$$
y=y_{max}+\frac{V-V_{max}}{10^6A_{max}}.
$$

This extrapolation is intentional and is also used for reservoir-like water
bodies represented by these tables.

## Accounting for exchanged water

For a group of catchments, let $V$ denote total river and floodplain storage.
Over one model interval, all terms below are volumes in cubic metres.

$$
\Delta V = V_{\rm runoff} + V_{\rm surface} + V_{\rm links}
          - V_{\rm outlets} + V_{\rm assimilation} + V_{\rm clip}.
$$

- Runoff includes the terrestrial flow delivered to the river. Surface
  exchange includes rainfall less evaporation and infiltration over flooded area.
- Links include net channel and lateral inflow across the group's perimeter.
  Each internal transfer cancels between its two endpoints.
- Outlets contribute accepted export less import. The boundary ledger
  covers configured outlets only. A domain budget also includes ordinary
  outlets, with each exchange counted once.
- Assimilation contributes accepted additions less withdrawals. Clipping
  contributes the volume needed to raise a negative provisional storage to zero.

The two [output ledgers](../architecture/io-reference.md#output-files)
describe separate terms in this balance. For example, an accepted outlet
export of 3,600 m³ and an accepted observation addition of 900 m³ together
reduce storage by 2,700 m³. A complete storage check also needs the other
terms, including any clipping, at the solver's temporal resolution.

## Initial and downstream boundary conditions

Local-inertial discharge is initialized to $Q_0$, not to zero. For channel
width $B$ in metres, river slope $S_0$ in metres per metre, and Manning
roughness $n$ in $\mathrm{s\,m^{-1/3}}$, the initial depth is

$$
h^0=\frac{
\left(\dfrac{nB^{2/3}}{\sqrt{S_0}}\right)^{0.6}Q_0^{0.6}
}{B}+10^{-5}.
$$

$h^0$ is in metres. For reach length $L$ in kilometres, the initial
rectangular-channel volume is

$$
V^0=h^0B(1000L),
$$

in cubic metres. The initializer sets current flooded area to the greater of
the area interpolated at $V^0$ and the entire catchment area. Thus, in the
usual case, the first terrestrial balance starts with the whole catchment
marked as flooded; after the first inertial continuity update, flooded area is
instead the interpolated value capped at catchment area. This literal
implementation detail can affect the first timestep.

A requested hotstart is loaded after the initializers and replaces their
state, including the flooded-area state.

At an ordinary local-inertial outlet:

- `downstream_boundary_slope` is converted from metres per kilometre to metres
  per metre; a converted value above $10^{-12}$ m/m extends bed and
  water-surface elevation downstream;
- a converted slope at or below that cutoff, including zero and negative
  values, uses a fixed downstream head at the outlet catchment's bankfull
  elevation. The cell's own stage remains free to evolve.

An explicit [downstream hydraulic boundary](river-boundaries.md) overrides the default at its outlet. Physical lateral
connections contribute signed transfers between storage cells.
The [migration reference](../migration/overview.md#river-boundary-and-substitution-migration)
distinguishes this retained global fallback from the retired dam marker,
release replacement and storage cap.

[Stage observations](river-assimilation.md#stage-and-storage) target the local catchment storage.
[Wind stress](wind-stress.md) adds a projected source to the main-channel
momentum numerator and is held fixed through the outer interval.
