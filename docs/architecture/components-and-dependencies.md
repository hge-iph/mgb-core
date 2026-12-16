# Components and dependencies

MGB is a single Fortran executable organized into simulation, hydrology, I/O,
shared-variable, and common-utility components. This page defines the
responsibility and dependency rules for those components. The
[Architecture overview](architecture.md) introduces the complete system,
while [Execution and data flow](execution-and-data-flow.md) describes their
runtime collaboration.

## Common utilities

Common modules provide focused services that can be reused by the rest of the
model without owning scientific state or model files.

| Module | Responsibility |
| --- | --- |
| `date_time` | Calendar parsing and formatting, Julian-day conversion, and timestep-count calculations |

`date_time` has default-private visibility and exposes its documented
procedures. It uses intrinsic modules.

## Shared variables

The five modules under `src/common/vars` contain flat module variables. They do not
define derived types or additional storage aggregates.

| Module | Responsibility |
| --- | --- |
| `attributes` | Fixed catchment geometry, classifications, connectivity, HRU composition, channel roughness, and raw floodplain geometry |
| `config` | Dimensions, fixed capacities, simulation and routing options, output and hotstart options, paths, file units, and schedules |
| `forcing` | Current and historical meteorology, climatology, outlet and observation definitions, and packed boundary, observation and wind series |
| `parameters` | Scientific coefficients, derived river parameters, prepared routing tables and topology, and sparse wind mappings |
| `state` | Calendar state, evolving terrestrial and river values, routing work arrays, diagnostics, and output serialization buffers |

These modules are default-public by design. Access is controlled at every
consumer with an explicit `use ..., only:` list. Allocation, deallocation, and
storage management remain in the module that owns the affected variables.
Required dimensions are passed as scalar arguments, so the variable modules
do not depend on one another. Scientific initialization is separate from
storage management: hydrology procedures populate initial model state, and I/O
procedures can load or restore values in these namespaces.

## Hydrology

| Caller | Scientific responsibility |
| --- | --- |
| `runner` | Schedules input loading, prepares catchments and loads enabled river forcing, initializes methods and couples catchment and river timesteps. |
| `catchment` | Iterates over active catchments and HRUs, connects energy and water balances, and accumulates area-weighted contributions. |
| `soil_water_balance` | Selects the soil method and supplies the state for one catchment/HRU and coefficients for its subbasin/HRU. |
| `surface_evapotranspiration` | Supplies radiation, weather, soil moisture and the carried resistance factor to the selected ET method. |
| `interception`, `radiation`, `runoff_routing` | Supply the canopy store, radiation options and terrestrial routing stores to their respective calculations. |
| `river_inertial`, `river_muskingum` | Integrate the network with each method's substeps. Inertial routing also owns stage-to-storage relaxation and physical outlet conditions. |
| `river_assimilation` | Samples instantaneous observations, calculates shared discharge feedback, and accounts for artificial lateral water. |
| `river_inertial_boundary_conditions` | Evaluates downstream forcing and accounts for physical exchange at inertial outlets. |
| `river_series` | Samples or integrates timestamped data using pure functions. |
| `river_inertial_wind_stress` | Projects meteorological wind onto the downstream river bearing. |
| `river_inertial_lateral_connections` | Evaluates signed open and overbank transfers and their timestep constraints. |

## River method ownership

```text
hydrology/river/
  series.f90
  assimilation.f90
  local_inertial/
    routing.f90
    boundary_conditions.f90
    lateral_connections.f90
    wind_stress.f90
  muskingum_cunge/
    routing.f90
```

`river_inertial` and `river_muskingum` expose their existing preparation,
initialization and routing entry points. The runner selects the method and
schedules those calls. Each method owns its numerical integration and storage
adapter. Stage-to-storage relaxation belongs to local-inertial routing.
Downstream hydraulic conditions, lateral connections and wind also belong to
that method, with explicit `river_inertial_*` module names.

The common `river_assimilation` module owns observation qualification,
discharge integral feedback and artificial-water accounting used by both methods.
`river_series` supplies shared pure sampling and integration kernels. Shared
modules cannot import method implementations, and the two routing methods
cannot import one another. The architecture checker enforces these import
rules and the exact source locations.

Input readers populate the existing flat variable namespaces. `output_io`
writes both physical and artificial volume ledgers. `hotstart_io` owns binary
state and both river companion formats. Numerical modules retain their
scientific responsibilities without opening model files.

## Module dependencies

The runner calls hydrology and I/O. Scientific coordinators call process
routines, which can read the five variable modules and pass explicit
arguments to equation kernels. I/O reads and writes the shared arrays. Boundary, assimilation and wind readers use the
shared `series_io` parser. I/O uses
configuration for paths, units, dimensions and record interpretation. The
runner selects inputs and applies scientific preparation.
Utilities depend only on other utilities. The variable modules receive
allocation dimensions as arguments.

`scripts/check_fortran_architecture.py` checks explicit imports, visibility,
cycles, shared storage, and allowed scientific module imports. Its `SCIENCE_CALLS`
table records allowed project-module import relationships.

Outlet and assimilation definitions have independent catchment maps and packed
timestamp and value arrays in `forcing`. Each series occupies a contiguous
range identified by its offset and count. Wind coefficients and
catchment-to-direction mappings live in `parameters`. Controller memory and
the two interval volume ledgers live in `state`. The runner resets the ledgers
before routing advances an outer interval.

Both river methods call `river_assimilation`. Inertial routing also calls
`river_inertial_boundary_conditions`, `river_inertial_lateral_connections` and the inertial wind
helper in `hydrology/river/local_inertial/wind_stress.f90`. The evaluators share pure
sampling operations in `river_series`. The readers share text parsing in
`series_io`.

## Writers and state lifetimes

The shared namespaces store one run's data. A process routine can mutate a
selected array element directly or pass it by reference to an equation
procedure. `intent(inout)` on an argument documents that mutation at the
numerical interface. An explicit `use ..., only:` list identifies access to
shared arrays in the process adapter.

| Data | Writers and lifecycle |
| --- | --- |
| Geometry and HRU fractions in `attributes` | Static I/O decodes file values. Runner preparation applies reach-length floors, outlet selection and inertial water-HRU redistribution before scientific initialization. |
| Soil, vegetation and river coefficients in `parameters` | Readers load coefficients. Preparation derives reference flow, topology and stage-area-volume tables. |
| Meteorology in `forcing` | Meteorological I/O refreshes current arrays. The runner preserves previous air temperature before reading the next step. |
| Soil and interception stores in `state` | `initialize_catchment` establishes cold-start values. The selected soil and canopy methods update individual catchment/HRU elements. Hotstart reading can override initialized values. |
| Terrestrial stores and component flows | `update_catchment` adds generated HRU volumes in traversal order. `release_linear_stores` applies the accumulated capillary debit and updates storage and discharge. |
| Hydraulic arrays in `state` | Routing initializers populate the method state. River methods update network and substep arrays in place. |
| ET resistance factor | `initialize_catchment` initializes one scalar. ET carries it between evaluations, including HRUs, catchments and timesteps. |
| Throughfall and floodplain exchange arrays | Catchment calculations supply the outer-step vertical exchanges used by inertial continuity. The last active HRU supplies the catchment throughfall. |
| Previous outer discharge | `run_hydrology_step` records the completed inertial discharge as retained `real32` outer-step history. Current observation controllers use separate `real64` memory. |
| Diagnostics and serialization buffers | Catchment and river calculations reset or accumulate diagnostics at their scientific intervals. `pack_model_outputs` converts completed values into output buffers in `state`, and output I/O writes those records. |

Allocation and initialization have separate entry points. The five variable
modules receive scalar allocation dimensions and release their own arrays.
Scientific initialization belongs to the catchment and river implementations,
with the runner scheduling those calls. Enabled river readers populate their
independent series banks and catchment mappings after routing preparation.

### Array indices, units and precision

```mermaid
flowchart LR
    C[Catchment index] --> H[State indexed by catchment and HRU]
    C --> S[catchment_subbasin]
    S --> P[Soil coefficients indexed by subbasin and HRU]
    C --> R[climate_region]
    R --> V[Vegetation indexed by HRU month and climate region]
    C --> T[River state by catchment and tables by point and catchment]
```

HRU stores and accepted water fluxes use mm and mm per outer timestep.
Catchment areas use km², terrestrial and hydraulic volumes use m³, and river
and component discharges use m³/s. The catchment coordinator converts accepted
HRU depths to area-weighted volumes and discharge. The detailed
[soil exchange](../development/extending-processes.md#soil-exchange-and-accepted-fluxes)
records the values available to an alternative formulation.

Soil coefficients retain `real32` storage and soil state retains `real64`.
The process adapter converts coefficients at the numerical interface. Timestep
arguments can remain `real32` even when the calculation uses `real64` water
and fluxes. Diagnostics include ordered `real32` accumulations. Each source
declaration remains the reference for a field's exact shape and kind.

## Process adapters and equation procedures

The soil adapter reads shared coefficients and storage, selects the method
and supplies scalar arguments. The method jointly adjusts the store, accepted
ET and runoff/drainage outputs. Those arrays already contain the updated
store when the call returns. The catchment coordinator consumes the accepted
fluxes, performs HRU weighting and updates the downstream balances.

ET and canopy calls also share an interval. ET supplies potential demands.
Canopy interception changes precipitation into throughfall, updates canopy
storage and returns accepted evaporation with a remaining-energy fraction.
The coordinator scales soil demand with that fraction before the soil balance.
The [execution reference](execution-and-data-flow.md#scientific-handoffs)
shows this ordering.

The current equation modules include `soil_single_layer`, `penman_monteith`,
`canopy_storage_capacity`, `radiation_balance`, `linear_stores` and
`river_series`. They receive numerical arguments rather than accessing
shared model arrays. The extension guide describes additional state, changed
exchanges and the source registrations involved in a new method.

## Import-policy scope

The architecture checker classifies each project module and examines its
`use` statements. The executable in `simulation/main.f90` has a specific list
of allowed imports. The runner can coordinate the other classified modules.
Hydrology and I/O can import shared-variable and common modules. Hydrology
imports between processes and their implementations follow `SCIENCE_CALLS`.
The shared-variable modules have no project-module dependencies.

For example, `soil_water_balance` can import `soil_single_layer`, and
`catchment` can import `soil_water_balance`. A new soil method becomes another
allowed dependency of `soil_water_balance`. An additional snow process has
an edge from `catchment` to its process module and from that module to its
implementation. Independent ET and soil methods exchange their results through
the catchment sequence.

The checker also verifies default visibility, explicit project imports,
module placement, cycles and mutable storage outside the variable modules.
It detects explicit saved locals and initialized locals with implicit saved
lifetime. The import metadata establishes allowed dependencies. Scientific
tests verify actual dispatch, transfer timing, balances and mutation behavior.
