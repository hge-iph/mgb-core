# Execution and data flow

The simulation layer coordinates preparation, timestep execution, and
shutdown. Every I/O and scientific procedure receives its data dependencies as
arguments. [Components and dependencies](components-and-dependencies.md)
defines the objects and process contracts.

## Preparation and initialization

`main` opens the log, reads configuration into domain objects, allocates
storage, and calls `prepare_simulation`. Static input initially supplies a
routing flag per catchment; the runner replaces the entire array with the
global `routing_mode`. The runtime uses one routing method for the domain.

Catchment concentration time and Muskingum reference parameters are prepared
for every run. Inertial mode also reads floodplain input and prepares topology
and stage/area/volume tables. Meteorological streams are opened afterwards.

`run_simulation` opens outputs, initializes the inertial reservoir map, loads
enabled reservoir data, and prepares the active reservoir list. It initializes
land state and routing state, then restores a configured hotstart. Both
routing modes retain the established Muskingum initialization; inertial mode
additionally initializes its hydraulic state.

## Outer timestep

```text
optional beginning-of-step hotstart
    ↓
clock conversion → previous temperature ← current temperature
    ↓
read current forcing
    ↓
land_step: radiation → ET context → interception → soil → terrestrial routing
    ↓
river_step: selected routing schedule and reservoir boundaries
    ↓
round hydraulic discharge into scientific real32 outer-step history
    ↓
pack output buffers → write outputs → advance Julian date
```

`land_step` uses canopy throughfall and ET demand in the same HRU evaluation.
It commits accepted soil/canopy storage, accumulates generated flow into the
terrestrial reservoirs in HRU order, and releases those stores in the same
outer timestep.

Meteorology remains a forcing input. The separate `land_river_exchange`
contains derived throughfall, lateral flow components, floodplain infiltration,
and potential open-water evaporation. Exported throughfall retains the former
last-active-HRU calculation and real32 rounding. Skipped catchments retain the
current precipitation as their exchange value.

## Routing schedules and history

Muskingum-Cunge consumes current component discharges and shifts the previous
lateral boundary before the coordinator performs its common lateral-flow sum.
Moving that sum ahead of routing would destroy the boundary history. Reach
substeps, upstream/downstream propagation, and substitution interpolation stay
within the Muskingum implementation.

For inertial routing, `river_step` first assembles current lateral flow and
prepares reservoir storage constraints. Each substep then follows this order:

1. Calculate the CFL-limited interval and truncate it at the outer-step end.
2. Advance elapsed time and compute prescribed reservoir releases for that
   substep from the previous outer-step real32 discharge and current target.
3. Calculate hydraulic discharge, applying enabled release constraints after
   the Froude limiter.
4. Update continuity, retain the existing volume limiter and reservoir cap,
   then interpolate stage and area.

Discharge and continuity keep separate OpenMP phases and their barriers.
Pseudo-2D face accumulation retains its existing ordering.

`river_state%previous_outer_discharge` records scientific history independently
of output buffers. It is rounded at the former output-packing point. The
current hotstart format omits this history and ET resistance carry. The
existing first-step reservoir interpolation also lacks a defined previous
output value. Reservoir startup and uninterrupted/restarted equivalence
therefore require separate numerical decisions and coverage.

Land infiltration uses flooded area at the outer-step start; inertial
continuity applies its depth sink over evolving substep areas. The current
formulation consequently does not guarantee equal integrated debit and credit
for that exchange. A conservative revision supplies a shared accepted volume
with an explicit area/time basis.

## Hotstart and shutdown

Hotstart modes retain their existing timing and payload layouts. Read mode 1
restores both water-balance and hydraulic payloads after initialization.
Write modes 2 and 3 call the writer at each timestep start; mode 2 also loads a
schedule that the current writer does not consult. Modes 1 and 3 write after
the loop. Water-balance payload values retain their real32 packing and
hydraulic payload values retain real64 packing.

The runner closes model and meteorological streams. The application reports
elapsed time and closes the log; owned allocatable components finalize with
their objects.
