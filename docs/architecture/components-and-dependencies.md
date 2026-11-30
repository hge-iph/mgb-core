# Components and dependencies

The application owns data instances. Scientific processes evaluate narrow
inputs and return fluxes or candidate solutions. Simulation coordinators commit
state and sequence process calls. Large routing arrays are updated in place
through explicit `intent(inout)` arguments.

## Domain types

Modules under `src/common/types` have default-private visibility and expose named
types, constants, and allocation procedures. Their public names end in
`_types`; their source filenames describe the domain.

| Source | Types and responsibility |
| --- | --- |
| `common/types/configuration.f90` | Run settings, I/O settings, simulation clock, and fixed capacities |
| `common/types/geometry.f90` | Catchment/HRU geometry and classifications; river, floodplain, and face geometry |
| `common/types/meteorology.f90` | Meteorological options, current forcing, climatology, and previous temperature |
| `common/types/land.f90` | Soil and vegetation coefficients, soil/canopy and catchment stores, ET memory, scalar process inputs and solutions |
| `common/types/river.f90` | Prepared routing data, hydraulic state and history, river boundaries and land/river exchanges |
| `common/types/diagnostics.f90` | Scientific diagnostics and ordered real32 accumulators |

Soil parameter arrays retain `(subbasin, HRU)` dimensions and real32 values;
soil storage retains `(catchment, HRU)` dimensions and real64 values. Vegetation
coefficients retain `(HRU, month, climate region)` dimensions. Separate arrays
remain independently allocated; passing a derived type passes its descriptors,
with no deep copy of those arrays.

The application allocates domain storage after reading dimensions. Boundary and
wind series are allocated when their input is loaded; connection state is sized
by the connection count. Allocatable
components are released with their owning objects. Fixed file-unit constants
belong to `io/file_units.f90`; input-header scratch belongs to its parser.

## Ownership and mutation

An owner is a concrete instance created by `main`, rather than a module-global
singleton. The runner passes those instances through initialization and each
outer timestep. A type module describes storage; calling its allocation helper
establishes array extents, while scientific initialization establishes values.

```mermaid
flowchart TD
    M["main owns independent instances"] --> G["Geometry + parameters<br/>read and prepared at startup"]
    M --> F["Forcing<br/>refreshed by meteorological I/O"]
    M --> S["Persistent scientific state<br/>soil, canopy, catchment, river, ET memory"]
    M --> X["Exchange and boundary objects<br/>values connecting processes"]
    M --> D["Scientific diagnostics"]
    G --> C["Simulation coordinators<br/>explicit arguments"]
    F --> C
    S --> C
    X --> C
    C --> K["Scientific calculations<br/>scalar results or explicit array updates"]
    K -->|"Accepted results"| C
    C -->|"Commit and accumulate"| S
    C --> D
```

| Data category | Writers and lifetime |
| --- | --- |
| `catchment_geometry`, `river_geometry` | Static I/O and preparation populate run-wide geometry |
| Soil, vegetation and catchment parameters; `river_parameters` | Input and scientific preparation populate coefficients, topology, lookup tables, wind mappings and connection geometry |
| `atmospheric_forcing` | Meteorological I/O refreshes current values; runner preserves previous temperature before the read |
| `soil_state`, `canopy_state`, `catchment_state` | Initialization/hotstart establish stores; `land_step` commits HRU solutions and catchment routing updates |
| `evapotranspiration_memory` | `land_step` commits the next resistance factor after each ET preparation |
| `river_state` | Routing updates hydraulic arrays in place; advance records real32 outer-step discharge history |
| `land_river_exchange` | Land produces component flows and sinks; river coordination manages the lateral-flow history |
| `river_boundaries` | Read-only prescribed definitions and series; conditions are transient and volumes belong to river diagnostics |
| `water_diagnostics` and its land, river and ET components | Coordinators and routing accumulate physical diagnostics |
| `output_buffers` in `output_io` | The runner owns opaque records; output I/O packs and serializes their private fields |

Land, river and shared ET diagnostics retain their real32 accumulation kinds
and update order. Scientific routines receive those diagnostic owners.
`output_io` copies completed diagnostics into its private serialization fields.

`advance_land` receives routing methods and flooded-area
arrays as read-only inputs. The river state and parameter objects remain
outside that interface. `river_step` calls the routing facade's network and
hydraulic phase operations; the facade owns concrete method selection.

### Array dimensions and physical scales

```mermaid
flowchart LR
    C["Catchment index"] --> H["State: catchment × HRU<br/>soil and canopy water"]
    C --> B["catchment_subbasin"]
    B --> P["Soil coefficients: subbasin × HRU"]
    C --> Z["climate_region"]
    Z --> V["Vegetation: HRU × month × region"]
    C --> R["River state: catchment<br/>Tables: level × catchment"]
```

HRU water depths use millimetres; catchment stores and hydraulic water volumes
use cubic metres; routing discharges use cubic metres per second. The land
coordinator applies HRU fractions, catchment areas and timestep conversions
before aggregation. Soil coefficients remain real32, whereas HRU stores and
routing calculations use real64. See source component declarations for each
field's exact kind and shape.

## Land processes

`land_step` preserves the catchment/HRU traversal, active-domain filters,
ordered accumulations, and separate open-water HRU branch. Its process calls
have these responsibilities:

| Process | Contract |
| --- | --- |
| `radiation` | Pure `compute_net_radiation(radiation_inputs)` returns radiation and vapour-pressure quantities |
| `evapotranspiration` | Prepare method context and next resistance memory; compute soil ET demand using the canopy energy fraction |
| `interception` | Pure `solve_interception` returns throughfall, evaporation, next canopy water, and remaining energy fraction |
| `soil` | `solve_soil` returns next soil water and jointly accepted water-balance fluxes |
| `catchment_routing` | Prepare concentration time and update the three terrestrial linear stores |

The current ET method is `penman_monteith`; the current soil method is
`single_layer`. The latter combines ARNO runoff, Brooks–Corey drainage, groundwater
drainage, capillarity, floodplain infiltration, and the existing iterative
water-availability correction. Its next storage and accepted fluxes form one
solution.

```fortran
radiation_flux = compute_net_radiation(radiation_input)
et_context = prepare_evapotranspiration(method, et_input, radiation_flux, dt, memory)
canopy_solution = solve_interception(si, p, lai, et_context%wet_canopy_demand, dt)
soil_input%throughfall = canopy_solution%throughfall
soil_input%et_demand = compute_soil_et(method, et_context, canopy_solution%remaining_energy_fraction)
soil_result = solve_soil(soil_method, water, soil_parameters_hru, soil_input)
```

`land_step` commits these solutions and aggregates their accepted fluxes in the
same HRU. ET memory has one sequential lifetime for a run. The dry-soil
resistance carry remains explicit and prevents independent parallel HRU
execution under the current formulation.

## River processes

`river_channel_routing` owns the Muskingum-Cunge and inertial implementations
and their preparation and initialization. It exposes the CFL, discharge and
continuity phases plus boundary evaluation, wind projection, lateral
connection proposals and donor acceptance. `river_step` sequences these
operations. Muskingum retains its internal reach and network schedule.

`river_parameters%wind` owns the sparse coefficient/direction mapping and
`river_parameters%connections` owns static connection geometry.
`river_types` contains the boundary, series, wind and connection records alongside
existing river definitions. `river_boundaries%prescribed` owns read-only definitions
and series. Evaluated catchment conditions are transient step values;
`river_diagnostics` owns requested, accepted and unmet real64 boundary volumes.
`river_state%connections` owns accepted real64 discharge per connection. The old
catchment-sized face-discharge slot exists only as reserved restart serialization.

The shared `boundary_conditions.f90` evaluates physical point values and exact
integrals. Both method adapters consume the same input definitions. MC accepts
nonnegative discharge; inertial supports signed discharge and external outlet stage.
Each adapter controls the specified outgoing contribution and preserves independent
tributaries at confluences. Land calculations advance at prescribed catchments.

The facade schedules named method phases. Inertial owns outer-start wind preparation,
stage/connection CFL contributions, main and lateral proposals, joint donor acceptance
and continuity. Every inertial substep uses the same algorithm. Donors provide stored
water plus local net sources, reverse flows select their actual donor, and incoming
transfers are credited after the explicit substep. Internal transfers enter the two
balances with equal and opposite signs. A vertical flux deficit is diagnosed before
routing; material negative storage aborts. Only scale-derived roundoff is zeroed.

MC owns its left/right segment traces, exact prescribed transfer integrals, component
water stores and endpoint/reach histories. Its conservative recurrence, admissible
coefficients and distinct endpoint/mean semantics are documented in
[Muskingum-Cunge routing](../model/muskingum-cunge-routing.md).

## I/O and simulation

I/O reads and serializes explicit objects and owns runtime files. Namelist
adapters retain existing bare keys while transferring values into domain
objects. Scientific routines receive no paths or file-unit state.

`main` owns the instances. `initialization` allocates and prepares them. The runner schedules forcing, physical intervals, checkpoints and output. Within each interval, `advance` calls land and river and records discharge history.

## I/O module inventory

| Module | Responsibility |
| --- | --- |
| `configuration_io` | Namelists, run dimensions/options and initial calendar |
| `static_input_io` | Catchment, calibrated parameter and floodplain inputs |
| `meteorological_io` | Climatology and forcing stream lifecycle |
| `boundary_io`, `wind_io` | Prescribed boundary and sparse wind adapters |
| `connection_io` | Additional connection geometry and ID-keyed restart companion |
| `series_io` | Shared strict text and calendar-series parsing |
| `boundary_output_io` | Requested, accepted and unmet boundary volumes |
| `hotstart_io` | Main binary payloads, exact MC-state companion and schedule input |
| `output_io` | Configured output stream lifecycle and serialization |
| `log_io`, `file_units` | Log lifecycle and fixed file-unit constants |

`date_time` supplies shared calendar arithmetic. Configuration and restart I/O own their text formats. Local-inertial routing owns its lookup-table interpolation.

## Extension and policy

A new method adds its named implementation under the process directory,
necessary parameter/state definitions, and selection in the facade. A method
whose coupling interval or physical exchanges differ extends the coordinator
contract explicitly. A new process adds its domain definitions, scientific
module, and coordinator connection. Sibling process implementations remain
independent.

The architecture checker records explicit facade, method and helper ownership
in `PROCESS_MODULES`, independently of physical-domain directories. It checks visibility, explicit imports, dependency direction,
circular imports, module-level mutable storage, and explicit saved state.
The policy additionally rejects cross-method imports, concrete-method dependencies from shared river modules, and facade imports of inertial implementation helpers. Methods use helpers inside their own method directory. Scientific
processes depend on types and common utilities; their interactions pass
through coordinators. Type modules depend only on other type modules.

### Allowed module dependencies

```mermaid
flowchart TD
    R[Simulation lifecycle] --> I[I/O]
    R --> S[Simulation steps]
    S --> P[Public processes]
    P --> M[Scientific methods]
```

Shared domain definitions live under `common/types/`. Type modules can import
other type modules. Physical steps receive explicit data and call public
processes. File access belongs to the simulation lifecycle and I/O modules.

A soil method obtains ET demand from its arguments; it does not import the ET
implementation. The routing facade owns its boundary and connection helpers;
`river_step` determines when they run. `series_io` is the shared input parsing
helper. `hotstart_io` calls `connection_io` for the companion alongside its own
payloads. These explicit I/O dependencies are recorded in the architecture checker.

The policy is executable:

```bash
python3 scripts/check_fortran_architecture.py
```

The checker also enforces explicit `only:` imports, default-private modules,
contained procedures and the approved application entry point. It rejects
circular dependencies, module-global mutable instances, and saved mutable
procedure state. Tests under `tests/architecture` exercise that policy.
