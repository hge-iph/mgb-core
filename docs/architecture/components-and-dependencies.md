# Components and dependencies

The application owns data instances. Scientific processes evaluate narrow
inputs and return fluxes or candidate solutions. Simulation coordinators commit
state and sequence process calls. Large routing arrays are updated in place
through explicit `intent(inout)` arguments.

## Domain types

Modules under `src/types` have default-private visibility and expose named
types, constants, and allocation procedures. Their public names end in
`_types`; their source filenames describe the domain.

| Source | Types and responsibility |
| --- | --- |
| `types/configuration.f90` | Run settings, I/O settings, simulation clock, and fixed capacities |
| `types/geometry.f90` | Catchment/HRU geometry and classifications; river, floodplain, and face geometry |
| `types/meteorology.f90` | Meteorological options, current forcing, climatology, and previous temperature |
| `types/land.f90` | Soil and vegetation coefficients, soil/canopy and catchment stores, ET memory, scalar process inputs and solutions |
| `types/river.f90` | Prepared routing data, hydraulic state and history, external river boundaries, land/river exchanges, and reservoir boundary constraints |
| `types/reservoir.f90` | Reservoir mapping, prescribed series, method selection, and prepared active reservoir indices |
| `types/diagnostics.f90` | Scientific diagnostics and real32 serialization buffers |

Soil parameter arrays retain `(subbasin, HRU)` dimensions and real32 values;
soil storage retains `(catchment, HRU)` dimensions and real64 values. Vegetation
coefficients retain `(HRU, month, climate region)` dimensions. Separate arrays
remain independently allocated; passing a derived type passes its descriptors,
with no deep copy of those arrays.

The application allocates domain storage after reading dimensions. Reservoir
outflow series are allocated when their input is loaded. Allocatable
components are released with their owning objects. Fixed file-unit constants
belong to `io/file_units.f90`; input-header scratch belongs to its parser.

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
`mgb_soil`. The latter combines ARNO runoff, Brooks–Corey drainage, groundwater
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

`routing` owns the Muskingum-Cunge and inertial implementations and their
preparation and initialization. Its phase interfaces expose the inertial CFL
calculation, discharge phase, and continuity phase. `river_step` coordinates
those phases with reservoir boundary updates. Muskingum retains its internal
reach and network schedule.

`reservoirs` owns prescribed-release interpolation and storage constraints.
Preparation builds an active mapped-catchment list using the hydraulic
subbasin bounds. Substeps evaluate only that list, so a disabled process adds
no full-domain reservoir scan. `reservoir_boundary` supplies requested flows
and volume limits to routing.

The current prescribed method retains the established hydraulic storage owner
and bankfull cap. `water_balance` currently prepares that cap; complete
reservoir storage integration and operating rules are scientific extensions.
A future conservative coupling assigns each physical store one owner and
uses the same accepted transfer volume in both balances.

## I/O and simulation

I/O reads and serializes explicit objects and owns runtime files. Namelist
adapters retain existing bare keys while transferring values into domain
objects. Scientific routines receive no paths or file-unit state.

`main` owns data instances and the application lifecycle. `runner` coordinates
input, scientific preparation, initialization, forcing, land and river steps,
output packing, and calendar updates. `land_step` and `river_step` expose the
inter-process numerical dependencies.

## Extension and policy

A new method adds its named implementation under the process directory,
necessary parameter/state definitions, and selection in the facade. A method
whose coupling interval or physical exchanges differ extends the coordinator
contract explicitly. A new process adds its domain definitions, scientific
module, and coordinator connection. Sibling process implementations remain
independent.

The architecture checker classifies new method/process files by their source
directory. It checks visibility, explicit imports, dependency direction,
circular imports, module-level mutable storage, and explicit saved state.
Methods can use private helpers within their own process directory. Scientific
processes depend on types and common utilities; their interactions pass
through coordinators. Type modules depend only on other type modules.
