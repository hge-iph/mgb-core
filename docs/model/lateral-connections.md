# Lateral connections

Lateral connections exchange water between two catchment river storages in
[local-inertial routing](local-inertial-routing.md). They represent additional
flow paths alongside the main downstream network, including bifurcations and
floodplain exchange. `lateral_connections_enabled=1` activates them and requires
`routing_mode=1`; the switch defaults to zero. Connection endpoints use the
core catchment ordering and belong to the active simulation domain.

## Flow and geometry

Each connection has its own width, flow-path distance, Manning roughness, and
sill elevation. The sill uses the same elevation datum as the catchment water
surfaces. Its effective flow depth is

$$
h_f=\max\left(\max(y_{from},y_{to})-z_{sill},0\right),
$$

where $y$ denotes water-surface elevation and all elevations and depths are in
metres. The surface gradient across the connection distance drives a
local-inertial discharge update with Manning friction. Width converts the
discharge per unit width to a volume flow rate.

Positive discharge flows from the configured `from` catchment to the `to`
catchment. Negative discharge reverses that direction. The sign of the proposed
discharge selects the actual donor, including when retained momentum
opposes the current surface gradient. The donor's water surface must exceed
the sill elevation. The two modes apply these conditions:

- `open` permits exchange below bankfull when the donor is above the sill.
- `overbank` additionally requires the donor's water depth to exceed its
  bankfull depth.

A closed or dry connection has zero discharge. Each wet update uses the
previous accepted discharge as its momentum history. Accepted flow persists
across routing substeps and model timesteps.

## Geometry selection

The sill represents the controlling elevation along the exchange path.
A surveyed crest or channel saddle expressed in the model datum sets
this threshold. Width represents the effective opening, distance follows
the hydraulic path between storages, and Manning roughness reflects the
resistance along that path. Observed onset of exchange constrains the sill
and mode. Flow magnitude after opening helps constrain width and roughness.
Shortening the distance increases the gradient for the same difference
in water level and also tightens the stability bound.

## Stability and accepted exchange

Every connection contributes a Courant timestep bound based on its own
distance $d_f$ in metres and effective depth:

$$
\Delta t_f=\alpha\frac{d_f}{\sqrt{g\max(h_f,0.001)}}.
$$

The routing timestep satisfies both the channel and connection bounds, along
with any external-stage constraint and the time remaining in the model step.
Short connections can therefore require smaller substeps than the main river
reaches.

The coordinator proposes channel and lateral flows before accepting transfers.
It sums all proposed withdrawals from each donor and applies one proportional
availability factor to that donor's outgoing flows. Availability includes
stored river water and local sources and sinks for the substep. Incoming routed
transfers enter storage at the end of that explicit substep.

The coordinator rebuilds each catchment's net lateral discharge from the
accepted connection flows. An accepted transfer contributes equal and opposite
terms to its two endpoints, so lateral exchange conserves water between river
storages. The accepted connection discharge supplies the next momentum update.
The terrestrial balance and vertical-flux accounting retain their existing
formulations.

## State and restart

Connection state contains one discharge per connection and supports more
connections than catchments. A fresh simulation initializes these discharges
to zero. Hotstarts restore them from the authoritative
`connection_state_DATE.txt` companion, keyed by connection ID. Enabled
connections require this companion when loading a hotstart. Missing files,
missing or unknown IDs, duplicate IDs, malformed records and nonfinite values stop
initialization. The required `MGB_CONNECTION_STATE_V1` format binds each ID to its
ordered endpoints, mode, width, distance, Manning roughness and sill elevation.
Changes to those values, including reversed orientation, stop initialization.
Whole connection records can be reordered because the configured IDs determine
the mapping; geometry and discharge retain full real64 precision.

The main hotstart payload retains its established layout. The
[I/O reference](../architecture/io-reference.md) specifies the connection input,
configuration switch, and companion-file formats.
