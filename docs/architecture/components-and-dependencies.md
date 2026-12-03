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
| `forcing` | Current and historical meteorology, climatology, prescribed-boundary definitions and timestamped boundary and wind-direction series |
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
| `river_prescribed_boundary`, `river_series` | Evaluate observation series, update the discharge controller and accumulate lateral volumes. |
| `river_wind_stress` | Projects meteorological wind onto the downstream river bearing. |

## Module dependencies

The runner calls hydrology and I/O. Scientific coordinators call process
routines, which can read the five variable modules and pass explicit
arguments to equation kernels. I/O reads and writes the shared arrays. Boundary and wind readers use the
shared `series_io` parser. I/O uses
configuration for paths, units, dimensions and record interpretation. The
runner selects inputs and applies scientific preparation.
Utilities depend only on other utilities. The variable modules receive
allocation dimensions as arguments.

`scripts/check_fortran_architecture.py` checks explicit imports, visibility,
cycles, shared storage, and allowed scientific calls. Its `SCIENCE_CALLS`
table records caller-to-callee relationships.

Boundary definitions use parallel arrays in `forcing`. Each independent series
occupies a contiguous range in packed timestamp and value arrays, identified by
its offset and count. Boundary and wind series retain independent time grids.
Wind coefficients and catchment-to-direction mappings live in `parameters`.
Current boundary masks, values and interval volume diagnostics live in `state`.
The runner resets diagnostics before either river method advances an interval.

The river methods call the shared boundary evaluator. Boundary and wind helpers
call `river_series`; wind calculations are used by inertial routing. The
architecture checker permits `boundary_io` and `wind_io` to call `series_io`.
Other I/O-to-I/O and cross-process dependencies retain their explicit restrictions.
