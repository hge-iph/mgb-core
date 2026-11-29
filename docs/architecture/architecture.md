# Architecture overview

MGB separates simulation coordination, scientific processes, I/O, domain type
definitions, and independent utilities. The application creates the parameter,
forcing, state, exchange, and diagnostic objects. Procedures receive explicit
arguments; type modules contain definitions and allocation routines.

```text
src/
  common/
    date_time.f90
  coupling/
    coupled_step.f90, land_step.f90, river_step.f90
  hydrology/canopy/
    interception.f90, storage_capacity.f90
  hydrology/catchment/
    linear_stores.f90, runoff_routing.f90
  hydrology/reservoir/
    operation.f90, prescribed_release.f90
  hydrology/river/
    channel_routing.f90, local_inertial.f90, muskingum_cunge.f90
  hydrology/soil/
    single_layer.f90, water_balance.f90
  hydrology/surface_energy/
    evapotranspiration.f90, penman_monteith.f90, radiation.f90, surface_radiation_balance.f90
  io/
    configuration_io.f90, file_units.f90, hotstart_io.f90, log_io.f90, meteorological_io.f90, output_io.f90, reservoir_io.f90, static_input_io.f90
  simulation/
    initialization.f90, main.f90, runner.f90
  types/
    configuration.f90, diagnostics.f90, geometry.f90, land.f90, meteorology.f90, reservoir.f90, river.f90
```

## From a basin to a simulation

A catchment is a drainage unit with a river reach. Its hydrological response
units (HRUs) represent fractions with different soil and vegetation properties.
Land calculations evaluate each active HRU, combine its contributions at the
catchment scale, and deliver lateral flow to the river network.

```mermaid
flowchart TD
    F["Atmospheric forcing<br/>one value per catchment"] --> H["HRUs within each catchment<br/>canopy, ET and soil water balance"]
    H --> C["Catchment stores<br/>surface, subsurface, groundwater"]
    C -->|"Three lateral discharge components"| R["River network<br/>Muskingum-Cunge or local-inertial"]
    R --> D["Discharge, stage, flooded area and storage"]
    R -. "Flooded area available to the next land step" .-> H
    P["Prescribed reservoir releases<br/>inertial mode"] --> R
```

Solid arrows carry values within an outer timestep. The dashed arrow carries
hydraulic state into the following land evaluation. The
[execution diagrams](execution-and-data-flow.md) identify the exact timing.

## Four questions, four places in the code

| Question | Source entry point |
| --- | --- |
| Who owns a value and how is it indexed? | `types/`: definitions, array shapes and allocation |
| Which equation computes a quantity? | `hydrology/`: process interfaces and named methods |
| When does a process run and which values does it see? | `simulation/`: lifecycle and land/river coordinators |
| How does a value enter or leave a run? | `io/`: configuration, input, output and restart formats |

`common/` supplies calendar arithmetic. It holds
neither scientific storage nor simulation scheduling.

## Dependency direction

```mermaid
flowchart TD
    A["main<br/>application and owned instances"] --> B["runner<br/>lifecycle and outer timestep"]
    B --> K["coupled_step"]
    K --> L["land_step"]
    K --> R["river_step"]
    B --> I["I/O modules"]
    L --> LP["radiation · interception · ET<br/>soil · catchment_routing"]
    R --> RP["routing · reservoirs"]
    LP --> T["types<br/>definitions and allocation"]
    RP --> T
    I --> T
    LP --> U["common utilities"]
    RP --> U
    I --> U
```

Arrows show dependency direction, rather than water movement. The diagram
collects runtime dependencies into architectural groups; initialization owns scientific preparation. Individual
procedures also import the type definitions used by their argument lists.

Cross-process calls belong to the simulation coordinators. The ET, soil,
routing, and reservoir facades own their method imports. New methods share
physical input/output meanings and can introduce their own coefficients and
state within their process. New physical processes receive an explicit
connection in the appropriate coordinator.

`types/` is the sole data-definition layer. State has one owner, and array
kinds and dimensions retain their established numerical meaning. Forcing is
separate from derived land/river exchanges. Scientific history is separate
from serialization buffers.

## Reading route

1. [Components and dependencies](components-and-dependencies.md): owners,
   process boundaries, mutation rights and module rules.
2. [Execution and data flow](execution-and-data-flow.md): startup, one land
   evaluation, both river schedules, and values crossing timestep boundaries.
3. [Extending scientific processes](../development/extending-processes.md): an existing
   interface, method selection, and coupling choices for additional processes.
4. [I/O reference](io-reference.md): external contracts and restart payloads.
5. [Design decisions](design-decisions.md): numerical, performance and testing
   reasons behind the structure.

The [scientific model pages](../model/model-concepts.md) explain the equations
and discretization. The [migration reference](../migration/overview.md) locates
historical identifiers in the current owners.
