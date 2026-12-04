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
| `river_inertial`, `river_muskingum` | Integrate the network with each method's substeps and boundary conditions. |
| `river_assimilation` | Gates observations, calculates discharge and stage corrections, and accounts for artificial lateral water. |
| `river_boundary_conditions` | Evaluates downstream forcing and accounts for physical exchange at inertial outlets. |
| `river_series` | Samples or integrates timestamped data using pure functions. |
| `river_wind_stress` | Projects meteorological wind onto the downstream river bearing. |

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
cycles, shared storage, and allowed scientific calls. Its `SCIENCE_CALLS`
table records caller-to-callee relationships.

Outlet and assimilation definitions have independent catchment maps and packed timestamp and value arrays in `forcing`. Each series occupies a contiguous range identified by its offset and count. Wind coefficients and catchment-to-direction mappings live in `parameters`. Controller memory and the two interval volume ledgers live in `state`. The runner resets the ledgers before routing advances an outer interval.

Both river methods call `river_assimilation`. Inertial routing also calls `river_boundary_conditions` and the inertial wind helper in `hydrology/river/inertial/wind_stress.f90`. The evaluators share pure sampling operations in `river_series`. The readers share text parsing in `series_io`.
