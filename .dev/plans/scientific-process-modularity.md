# MGB architecture for interchangeable scientific methods

Physical processes have stable interfaces, explicit data, and replaceable
scientific methods. Simulation coordinators define how those processes
interact. The boundaries accommodate planned processes, including reservoir
operations, as well as the calculations present today.

The design below records the first modularity checkpoint. The [current architecture](../../docs/architecture/architecture.md) supersedes its source tree and module names. Domain restructuring and verification are recorded in [the domain checkpoint](../pr/modularity/domain-validation.md). Validation and checkpoint notes are in
[the refactor record](../pr/modularity/validation.md). Complete conservative
reservoir integration remains a scientific extension; the current method
retains prescribed releases and its hydraulic storage cap.

## Source structure

```text
src/
├── simulation/
│   ├── main.f90                    # Application lifecycle
│   ├── runner.f90                  # Forcing, land, river system, outputs
│   ├── land_step.f90               # HRU and catchment process coupling
│   └── river_step.f90              # Routing and reservoir coupling
│
├── types/                          # Data types and interfaces; replaces vars/
│   ├── configuration.f90           # Run settings, I/O settings, simulation clock
│   ├── geometry.f90                # Catchment/HRU geometry and network connectivity
│   ├── meteorology.f90             # Atmospheric forcing, climatology and history
│   ├── land.f90                    # Soil, canopy and catchment data types
│   ├── river.f90                   # Routing data, boundaries and land/river exchanges
│   ├── reservoir.f90               # Reservoir geometry, state, controls and exchanges
│   └── diagnostics.f90             # Diagnostic products and output buffers
│
├── hydrology/
│   ├── radiation.f90               # MGB net-radiation calculation
│   ├── interception.f90            # Canopy storage and evaporation
│   ├── evapotranspiration/
│   │   ├── evapotranspiration.f90   # ET interface and method selection
│   │   └── penman_monteith.f90      # MGB Penman–Monteith formulation
│   ├── soil/
│   │   ├── soil.f90                # Soil interface and method selection
│   │   └── mgb_soil.f90            # Combined MGB soil-water formulation
│   ├── catchment_routing.f90       # Three terrestrial linear reservoirs
│   ├── routing/
│   │   ├── routing.f90             # Routing interface and method selection
│   │   ├── river_muskingum.f90
│   │   └── river_inertial.f90
│   └── reservoirs/
│       ├── reservoirs.f90          # Reservoir process interface and method selection
│       ├── prescribed_release.f90  # Prescribed-outflow method
│       └── water_balance.f90       # Current prescribed-storage constraints
│
├── io/
│   ├── file_units.f90
│   ├── configuration_io.f90
│   ├── static_input_io.f90
│   ├── meteorological_io.f90
│   ├── reservoir_io.f90
│   ├── hotstart_io.f90
│   ├── output_io.f90
│   └── log_io.f90
│
└── common/
    ├── date_time.f90
    ├── interpolation.f90
    └── runtime_support.f90
```

**The target contains one data-definition layer: `types/`. Both `vars/` and
`data/` are absent.** The five flat variable modules are replaced by domain
types, and the application creates their instances. Scientific routines
receive those instances or smaller views through explicit arguments.

Names describe the science. `mgb_soil` covers ARNO runoff, Brooks–Corey
subsurface drainage, groundwater drainage, capillary rise, floodplain
infiltration, and their joint balance. Naming that whole method `arno` would
hide most of its responsibility. `penman_monteith` identifies the ET
formulation while retaining MGB's resistance and demand treatment.

The tree shows concrete process boundaries. Further methods receive their
scientific names when selected. Reservoir rules, additional soil formulations,
and other planned processes fit this structure without introducing a parallel
storage system.

## Dependency and call structure

```mermaid
flowchart TD
    main[main] --> runner[runner]
    runner --> io[I/O modules]
    runner --> land[land_step]
    runner --> river[river_step]

    land --> radiation[radiation]
    land --> canopy[interception]
    land --> et[evapotranspiration]
    land --> soil[soil]
    land --> catchment[catchment_routing]
    et --> pm[penman_monteith]
    soil --> mgb[mgb_soil]

    river --> routing[routing]
    river --> reservoirs[reservoirs]
    routing --> musk[river_muskingum]
    routing --> inertial[river_inertial]
    reservoirs --> prescribed[prescribed_release]
    reservoirs --> balance[water_balance]
```

Arrows show calls. Process facades select implementations within their own
process. Cross-process dependencies are coordinated by `land_step` and
`river_step`. Soil methods receive ET demand as data. Reservoir methods
receive relevant inflow, hydraulic conditions, and the coupling interval as
data. They do not call ET or routing implementations.

The compile-time dependency direction is:

```text
simulation ──────→ hydrology
     │                  │
     ├────────→ io      │
     │           │      │
     └───────────┴──────┴──→ types

common supplies independent utilities.
types never imports hydrology, I/O, or simulation.
```

I/O can read, populate, and serialize these types without importing equation
implementations. There is no model-wide context argument in scientific
kernels. For example, a soil evaluator receives its soil coefficients and
inputs rather than a configuration object containing file paths and river
options.

## What replaces each existing shared module

- **`attributes.f90`:** catchment geometry, HRU fractions, classifications and
  connectivity go to types defined in `types/geometry.f90`. Channel/floodplain geometry is represented
  explicitly for river and reservoir consumers.
- **`parameters.f90`:** soil and vegetation coefficients and terrestrial
  reservoir parameters go to land types. Muskingum coefficients and prepared
  inertial tables go to river types. Reservoir geometry, control coefficients
  and mappings go to reservoir types. Catchment time of concentration remains
  with terrestrial routing parameters.
- **`forcing.f90`:** atmospheric arrays, monthly climatology and previous
  temperature go to meteorology types. Substitution discharges and reservoir
  outflow series become river/reservoir boundary inputs.
- **`state.f90`:** soil, canopy, terrestrial reservoir, routing and reservoir
  stores go to their respective domain types. Calendar values become an
  explicit simulation clock. Diagnostic and serialization arrays go to
  diagnostics. Scientific history is separated from output packing.
- **`config.f90`:** run choices and dimensions become configuration types;
  paths and output/hotstart settings become I/O settings. Fixed file units and
  parsing scratch move into their owning I/O modules. Prepared routing maps
  and counts belong to prepared river/reservoir data.

This is a change in ownership, rather than another set of aliases for the
same global arrays. Existing array kinds and shapes can remain unchanged.

## State and parameter types

A type module defines several focused types. Sharing a source module does
not require passing every type to every routine. The following excerpt
illustrates current soil storage and parameter dimensions:

```fortran
! types/land.f90 — excerpt; module imports and visibility omitted.
type :: soil_parameters
    real(real32), allocatable :: max_storage(:, :)       ! subbasin, HRU; mm
    real(real32), allocatable :: arno_shape(:, :)         ! subbasin, HRU
    real(real32), allocatable :: subsurface_conductivity(:, :)
    real(real32), allocatable :: groundwater_conductivity(:, :)
    real(real32), allocatable :: pore_size_index(:, :)
    ! Additional capillary and floodplain coefficients.
end type soil_parameters

type :: soil_state
    real(real64), allocatable :: water(:, :)             ! catchment, HRU; mm
end type soil_state

type :: soil_fluxes
    real(real64) :: actual_et                            ! mm per model step
    real(real64) :: surface_runoff
    real(real64) :: subsurface_drainage
    real(real64) :: groundwater_drainage
    real(real64) :: capillary_rise
    real(real64) :: floodplain_infiltration               ! catchment-area basis
end type soil_fluxes
```

Canopy state, catchment reservoir state, and soil state are separate objects.
A layered soil method can have its own layer arrays and parameter type while
returning the same externally meaningful fluxes. The current single-store
layout is not imposed on every future method.

Meteorology remains immutable to scientific consumers. Current catchment
code overwrites precipitation for river use; that derived quantity becomes a
named land/river exchange, separate from raw atmospheric precipitation.

## Land process sequence

`land_step` coordinates each catchment and its active HRUs in the current
order. This schematic illustrates the dependencies for a soil HRU:

```fortran
radiation = compute_net_radiation(radiation_inputs)

et_context = prepare_evapotranspiration( &
    & et_method, meteorology, vegetation, soil_condition, &
    & radiation, timestep, et_memory)

canopy_solution = solve_interception( &
    & canopy_initial, precipitation, canopy_parameters, &
    & et_context%wet_canopy_demand, timestep)

soil_inputs%throughfall = canopy_solution%throughfall
soil_inputs%et_demand = compute_soil_et( &
    & et_context, canopy_solution%remaining_energy_fraction)

soil_solution = solve_soil(soil_method, soil_initial, coefficients, soil_inputs)

! Commit next canopy/soil storage and aggregate accepted fluxes.
! The existing open-water HRU branch remains separate.
```

The facade calls the chosen ET formulation. Its method context contains only
values needed to finish that demand calculation. Interception consumes the
wet-canopy demand and returns throughfall and the remaining energy fraction.
The soil solution returns actual ET after water-availability limiting.

The current soil balance's iterative corrections remain part of the MGB soil
method. Flux calculation and integration can be separated inside another
method where its numerical formulation supports that split. Pure functions
suit small equation calculations and candidate solutions; subroutines suit
state commits, large array operations, and solvers with reusable workspace.

The current ET resistance carry is explicit method memory with its existing
sequential lifetime. The architecture exposes it without silently changing
its dry-soil behavior. Last-active-HRU exports and distinct water-HRU
thresholds also remain explicit numerical contracts.

## Reservoirs as a first-class process

Reservoir operations have their own parameters, storage, control state,
method selection, and water balance. Prescribed discharge is one method.
Operating rules and optimization-based controls can become additional methods
against the same physical exchange, with their own parameters and memory.

| Responsibility | Owner | Exchange |
| --- | --- | --- |
| Release decisions and operation memory | Reservoir operations method | Requested release over a defined interval |
| Reservoir storage and balance | Reservoir process | Actual inflow, outflow and external water fluxes |
| Ordinary channel/floodplain hydraulics | Routing method | Boundary fluxes, stages and hydraulic constraints |
| Coupling order and shared interval | River coordinator | Consistent accepted transfers between both processes |

The reservoir footprint and connected channel boundaries define which process
owns each physical store. Reservoir water is counted once. Routing does not
retain a second copy of that same volume as channel storage.

A release request and an accepted transfer are different quantities. A
reservoir method computes the requested operation; a coupled boundary
calculation resolves the operation against the relevant inflow and hydraulic
conditions. Both water balances consume the same accepted integrated volume.

```fortran
! simulation/river_step.f90 — conceptual coupling interval.
request = compute_reservoir_release( &
    & operation_method, operation_parameters, &
    & reservoir_initial, reservoir_conditions)

transfer = solve_reservoir_boundary( &
    & routing_method, hydraulic_conditions, request, interval)

call update_reservoir_storage( &
    & reservoir_state, &
    & transfer)
call update_routing_storage( &
    & routing_state, &
    & transfer)
```

This sketch shows the ownership and shared transfer, rather than prescribing
one explicit integration algorithm. Inflow or stage dependence can require
trial evaluations or a coupled solve from saved initial states before either
side commits. A requested release is not automatically delayed to the next
outer timestep.

`river_step` coordinates at the selected solver's appropriate coupling
resolution. Inertial routing retains CFL constraints and discharge/continuity
phases; Muskingum retains its reach/network ordering and boundary
interpolation. Different private coordination routines can accommodate those
schedules behind one outer `advance_river_system` entry point. A universal
fixed-step driver would unnecessarily constrain the science.

Today's prescribed-outflow behavior and volume cap have their own numerical
meaning. Extracting that method preserves its current timing and values.
Introducing a physically complete reservoir balance or new constraints is a
scientific extension, rather than an accidental consequence of moving files.

## Information within and across timesteps

```mermaid
flowchart LR
    forcing[Forcing for step n] --> land[Land processes]
    start[Hydraulic conditions at step start] --> land
    land -->|Current-step lateral flow and vertical exchanges| river[River coordinator]
    river --> routing[Routing method]
    river --> reservoirs[Reservoir process]
    routing --> accepted[Coupled accepted transfers]
    reservoirs --> accepted
    accepted --> next[Committed river and reservoir state]
    next -.-> future[Conditions for land step n plus 1]
```

Within the land step, canopy throughfall and ET demand feed soil immediately.
Accepted runoff reaches catchment stores and river routing within that same
model step. Reservoir interactions use the shared coupling interval.

Land/floodplain exchange records units, area basis, and time level. Current
soil infiltration uses start-of-step flooded area while inertial continuity
applies its sink over evolving substep areas. Explicit exchanges make this
existing conservation issue visible. A conservative coupling can use one
accepted transfer volume, with matching credit and debit, when that numerical
change is introduced.

Muskingum previous/current lateral boundaries remain explicit. The previous
single-precision discharge currently used by reservoir interpolation becomes
boundary history with the same rounding and timing, separate from output
packing. These data contracts preserve numerical relationships across module
boundaries.

## Adding scientific methods and processes

**A new method for an existing process** adds a named implementation and its
necessary parameter/state types. The process facade selects it. Its scientific
outputs retain their agreed meaning, while its internal storage and numerical
solver can differ. Other process implementations do not change. A formulation
with genuinely different coupling requirements extends the explicit contract
and coordinator deliberately.

**A new physical process** adds a domain type module when needed, a scientific
process module and methods, and an explicit connection in the relevant
coordinator. Reservoirs follow this pattern now. Their planned role determines
the boundary, with release policy and storage constraints now extracted from inertial routing.

Direct method selection is sufficient. No universal process base class,
string-keyed state dictionary, or event framework is required. Small scalar
contracts and owned preallocated arrays preserve the opportunity for inlining,
existing memory layouts, and fused land loops. Method selection can happen at
an appropriate outer boundary; existing ordered reductions and routing
parallel phases retain their numerical meaning.

The implementations are [land coordination](../../src/simulation/land_step.f90),
[the joint soil solve](../../src/hydrology/soil/mgb_soil.f90),
[timestep orchestration](../../src/simulation/runner.f90),
[prescribed reservoir release](../../src/hydrology/reservoirs/prescribed_release.f90),
and [inertial continuity](../../src/hydrology/routing/river_inertial.f90).
