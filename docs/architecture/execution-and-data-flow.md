# Execution and data flow

The simulation layer coordinates preparation, timestep execution, and
shutdown. Every I/O and scientific procedure receives its data dependencies as
arguments. [Components and dependencies](components-and-dependencies.md)
defines the objects and process contracts.

## Preparation and initialization

`main` opens the log, reads configuration into domain objects, allocates
storage, and calls `prepare_simulation`. Static input initially supplies a
routing flag per catchment; initialization replaces the entire array with the
global `routing_mode`. The runtime uses one routing method for the domain.

Catchment concentration time and Muskingum reference parameters are prepared
for every run. Inertial mode also reads floodplain input and prepares topology
and stage/area/volume tables. Meteorological streams are opened afterwards.

After routing preparation, enabled adapters read boundary definitions, sparse
wind direction and additional connection geometry. They validate targets and
series coverage against the prepared domain and actual run duration.

`run_simulation` opens outputs, initializes land and routing state, and restores
a configured hotstart, including the connection companion when enabled. Both
routing modes retain the established Muskingum initialization; inertial mode
additionally initializes its hydraulic state.

### Startup call sequence

```mermaid
flowchart TD
    M["main: create owned instances<br/>open log and read configuration"] --> A["Allocate arrays using configured dimensions"]
    A --> P["prepare_simulation"]
    P --> I["Read catchments, coefficients,<br/>substitution series and climatology"]
    I --> G["Apply global routing mode<br/>Read floodplain geometry for inertial mode"]
    G --> T["Prepare catchment concentration times<br/>and routing parameters/tables"]
    T --> E["Read enabled boundaries, wind and connections"]
    E --> F["Open meteorological inputs"]
    F --> R["run_simulation: open outputs"]
    R --> S["Initialize land and routing state"]
    S --> H{"Hotstart read mode 1?"}
    H -->|Yes| L["Restore existing payloads<br/>and enabled connection companion"]
    H -->|No| O["Enter outer timestep loop"]
    L --> O
```

Preparation computes reusable geometry-dependent information. Initialization
sets evolving stores and hydraulic values. A hotstart overrides those initial
values after both phases; allocation alone does not establish scientific
initial conditions.

## Outer timestep

```mermaid
flowchart TD
    B["Beginning of outer timestep"] --> H["Write beginning-of-step hotstart<br/>when mode is 2 or 3"]
    H --> C["Convert current Julian date to calendar"]
    C --> P["Save previous temperature<br/>then read current forcing"]
    P --> L["advance_land<br/>HRUs and catchment stores"]
    L --> R["advance_river_system<br/>selected hydraulic schedule"]
    R --> Q["Round inertial discharge to real32<br/>previous_outer_discharge"]
    Q --> O["Pack and write output records"]
    O --> N["Advance Julian date by model_timestep"]
    N --> E{"More outer timesteps?"}
    E -->|Yes| B
    E -->|No| X["End-of-run hotstart when configured<br/>close streams and report elapsed time"]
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

### Inside the land step

```mermaid
flowchart TD
    C["Next catchment"] --> A{"Active subbasin and<br/>no substituted-flow skip?"}
    A -->|No| C
    A -->|Yes| H["Next HRU with fraction ≥ 0.0001%"]
    H --> R["Read current weather, coefficients,<br/>soil/canopy stores and flooded area"]
    R --> N["Radiation calculation"]
    N --> E["Prepare ET context<br/>commit next resistance memory"]
    E --> I["Interception solution<br/>throughfall + remaining energy"]
    I --> D["Compute soil ET demand"]
    D --> S{"Maximum soil water<br/>greater than 0.001 mm?"}
    S -->|Yes| W["Soil solution<br/>next water + accepted fluxes"]
    S -->|No| O["Open-water branch<br/>routing-specific evaporation/runoff"]
    W --> U["Commit HRU stores<br/>add weighted flows to catchment stores<br/>and accumulate diagnostics"]
    O --> U
    U --> J{"More active HRUs?"}
    J -->|Yes| H
    J -->|No| K["Debit capillary transfer<br/>route three stores and release lateral flows"]
    K --> V{"More catchments?"}
    V -->|Yes| C
    V -->|No| Z["Land/river exchange ready"]
```

ET demand is a request. The soil solution contains the actual accepted ET,
drainage/runoff and next storage after the existing water-availability
correction. The coordinator commits that consistent solution together.
Canopy throughfall and remaining energy are used immediately by the same HRU;
there is no additional timestep between these calculations.

The ET resistance factor is a sequential run-owned memory. Dry-soil branches
can retain the factor from a previously evaluated HRU, including a previous
catchment or timestep. Changing HRU traversal or parallelizing this loop would
therefore change the current formulation.

## Routing schedules and history

Muskingum-Cunge consumes current component discharges and shifts the previous
lateral boundary before the coordinator performs its common lateral-flow sum.
Moving that sum ahead of routing would destroy the boundary history. Reach
substeps, upstream/downstream propagation, and substitution interpolation stay
within the Muskingum implementation.

For inertial routing, `river_step` first assembles current lateral flow and
projects the current wind source once at the outer interval's start. Each
substep follows this order:

1. Calculate channel, external-stage and connection CFL bounds; truncate the
   interval at the outer-step end.
2. Evaluate mean prescribed discharge over the exact substep and external
   stage at its start.
3. Calculate channel momentum, including wind, then apply the existing Froude
   limiter and prescribed discharge overrides.
4. Propose additional connection flows from their prior accepted discharges.
5. Jointly limit donor withdrawals when extensions are active, record accepted
   boundary volumes, and rebuild net lateral exchange.
6. Advance continuity and interpolate stage and area with the accepted flows.

Discharge and continuity keep separate OpenMP phases and their barriers.
The existing nonnegative volume safeguard remains; the reservoir-specific
bankfull cap is removed. The dormant legacy pseudo-2D path remains separate
from the new explicit connection geometry and state.

### River coordinator and substeps

```mermaid
flowchart TD
    B["Enter river_step"] --> M{"Muskingum-Cunge mode?"}
    M -->|Yes| MC["Route using current components<br/>shift lateral boundary history internally"]
    M -->|No| SUM["Common lateral-flow sum"]
    MC --> SUM
    SUM --> A{"Any inertial catchments?"}
    A -->|No| X["Return to runner"]
    A -->|Yes| P["Project wind at interval start<br/>elapsed = 0"]
    P --> CFL["Channel, stage and connection CFL<br/>truncate at outer-step end"]
    CFL --> R["Evaluate substep discharge mean<br/>and start-time external stage"]
    R --> Q["Channel momentum + wind<br/>Froude limiter → prescribed discharge"]
    Q --> F["Propose additional connection flows"]
    F --> LIMIT["Accept donor-limited transfers<br/>accumulate boundary volumes and lateral sums"]
    LIMIT --> V["Continuity with accepted fluxes"]
    V --> H["Interpolate stage and flooded area<br/>advance elapsed time"]
    H --> D{"Outer interval complete?"}
    D -->|No| CFL
    D -->|Yes| X
```

For Muskingum-Cunge, network advancement precedes the common lateral-flow
sum because shifting its boundary history needs the preceding outer-step
value. For inertial routing, boundary evaluation precedes momentum, and all
flow proposals precede donor acceptance and continuity. Limiting a connection
after continuity would debit and credit inconsistent volumes.

### What crosses a timestep boundary

```mermaid
flowchart LR
    subgraph START["Outer-step start"]
        F["Flooded area from completed hydraulics"]
        T["Previously read air temperature"]
        Q["Accepted connection discharge<br/>real64 momentum history"]
        S["Land stores and ET memory"]
    end
    subgraph CURRENT["Current outer step"]
        L["Land evaluation"]
        W["Current forcing read"]
        R["Additional connection proposal<br/>each inertial substep"]
        H["Hydraulic update"]
    end
    F --> L
    T --> W
    W --> L
    S --> L
    L -->|"Current lateral flows and sinks"| H
    Q --> R
    R --> H
    H --> NEXT["Next step: updated flooded area<br/>and rounded discharge history"]
```

The last diagram shows temporal dependencies, rather than module imports.
Land/canopy stores persist across steps; soil and interception fluxes are
current-step results. Muskingum has additional previous/current boundary
arrays, while inertial routing maintains evolving volume, stage and discharge
through its shorter hydraulic substeps.

`river_state%previous_outer_discharge` records scientific history independently
of output buffers. It is rounded at the former output-packing point. The
current main hotstart format omits this history and ET resistance carry.
General prescribed boundaries use absolute series time and do not depend on
previous outer discharge. The new connection companion preserves accepted
connection momentum history. Complete land/ET uninterrupted/restarted
equivalence remains a separate core issue.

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
hydraulic payload values retain real64 packing. Enabled connections add their
ID-keyed companion at the same read/write calls. The runner writes boundary
volume diagnostics after each completed outer step.

The runner closes model and meteorological streams. The application reports
elapsed time and closes the log; owned allocatable components finalize with
their objects.

## Files, owners and consumers

```mermaid
flowchart TD
    CFG["Configuration"] --> CI["configuration_io"]
    CI --> OPT["Settings, clock, I/O and process options"]
    STATIC["Catchment, calibration<br/>and floodplain files"] --> SI["static_input_io"]
    SI --> GEO["Geometry and coefficients"]
    MET["Climatology and meteorological streams"] --> MI["meteorological_io"]
    MI --> WEATHER["atmospheric_forcing"]
    RES["Muskingum substitution file"] --> RI["reservoir_io"]
    RI --> BND["river_boundaries"]
    EXT["Boundary, wind and connection files"] --> EI["boundary_io, wind_io, connection_io"]
    EI --> BND
    EI --> GEO
    GEO --> LAND["land_step"]
    WEATHER --> LAND
    OPT --> LAND
    LAND --> STORES["Land state + land_river_exchange"]
    STORES --> RIVER["river_step"]
    BND --> RIVER
    GEO --> RIVER
    WEATHER --> RIVER
    RIVER --> HYD["river_state"]
    LAND --> OUT["Scientific diagnostics"]
    RIVER --> OUT
    OUT --> OI["output_io → configured files"]
    HS["hotstart_io + connection_io<br/>existing payloads and companion"] <--> STORES
    HS <--> HYD
    HS <--> WEATHER
```

Restart payloads contain selected values rather than entire derived-type
objects. Scientific discharge history and ET resistance memory are currently
absent from those payloads. The
[I/O reference](io-reference.md) records formats and timing; changing a type
does not automatically change its on-disk representation.
