# Extending scientific processes

A **process** represents a physical responsibility such as soil water balance
or river routing. A **method** supplies a scientific formulation for that
responsibility. A **coordinator** chooses when processes exchange values and
which state updates occur together.

## Where a method fits

```mermaid
flowchart TD
    CONFIG["Configuration selector<br/>run_settings or process options"] --> COORD["Simulation coordinator"]
    COORD -->|"Physical inputs + coefficients + prior state"| API["Process interface<br/>soil_water_balance: solve_soil"]
    API --> SELECT{"Selected method"}
    SELECT --> CURRENT["soil_single_layer: solve_single_layer"]
    SELECT -. "Future method" .-> NEW["Another named soil formulation"]
    CURRENT --> RESULT["soil_solution<br/>next water + accepted fluxes"]
    NEW -.-> RESULT
    RESULT -->|"Commit once and exchange accepted fluxes"| COORD
```

Solid arrows describe the current call path; dashed arrows describe an
extension. ET, soil and reservoir dispatch use integer identifiers and `select case`
in their facades. The routing facade owns method selection and exposes network
advancement and hydraulic phases. Its coordinator retains their numerical
schedule and reservoir exchanges. The current architecture uses explicit procedure calls, rather than
an inheritance hierarchy or a dynamically registered plugin system.

| Process | Interface and current method |
| --- | --- |
| Evapotranspiration | `evapotranspiration.f90` → `penman_monteith.f90`; `et_method = 1` |
| Soil | `water_balance.f90` → `single_layer.f90`; `soil_method = 1` |
| River routing | `channel_routing.f90` → `muskingum_cunge.f90` or `local_inertial.f90`; global `routing_mode` |
| Reservoirs | `operation.f90` → `prescribed_release.f90`; `reservoir_method = 1` |

The ET, soil and reservoir selectors are optional keys in the `/model/`
namelist and default to the existing formulation. Unsupported method IDs
terminate at the process interface. Radiation, interception and catchment
routing currently expose one implementation each.

## A concrete soil boundary

The current signature in `hydrology/soil/water_balance.f90` accepts one HRU's values:

```fortran
function solve_soil(method, initial_water, coefficients, inputs, drainage_timescale) result(solution)
    integer(int32), intent(in) :: method
    real(real64), intent(in) :: initial_water
    type(soil_hru_parameters), intent(in) :: coefficients
    type(soil_inputs), intent(in) :: inputs
    real(real32), intent(in) :: drainage_timescale  ! days
    type(soil_solution) :: solution
```

The coordinator extracts coefficients from the subbasin/HRU arrays and state
from the catchment/HRU arrays. The method sees scalar physical values rather
than the basin, file configuration, or unrelated river work arrays.

```mermaid
flowchart LR
    P["soil_hru_parameters<br/>capacity, runoff shape,<br/>conductivities and thresholds"] --> S["solve_soil"]
    I["soil_inputs<br/>throughfall, ET demand,<br/>areas, interval, floodplain coupling"] --> S
    W["initial_water<br/>mm"] --> S
    S --> N["soil_solution.water<br/>accepted next storage, mm"]
    S --> F["soil_solution.fluxes<br/>actual ET, runoff, drainage,<br/>capillary rise and infiltration"]
```

`land_step` commits the solution and accumulates its accepted fluxes. The
combined MGB correction remains inside the soil method because storage bounds
and water-availability adjustments affect several fluxes jointly. Separating
its equations into independently committed processes would change that
numerical contract.

A compatible alternative can reuse this boundary. A multilayer soil method,
for example, needs additional owned state and may need a different coefficient
contract. Those requirements become explicit types and arguments; fitting a
method into a scalar single-store interface at the cost of hidden state would
weaken the architecture.

## Extending a method versus adding a process

```mermaid
flowchart TD
    Q{"Same physical responsibility<br/>and exchange meanings?"}
    Q -->|Yes| M["Add named method in existing process directory"]
    M --> T["Define required coefficients/state<br/>in the relevant types module"]
    T --> F["Extend facade selection and input configuration"]
    F --> C{"Same timing and accepted outputs?"}
    C -->|Yes| K["Existing coordinator schedule remains applicable"]
    C -->|No| U["Extend coordinator coupling explicitly"]
    Q -->|No| P["Add a process with its own scientific API"]
    P --> O["Define owned state and exchanges"]
    O --> U
    K --> V["Verify contracts, regression and performance"]
    U --> V
```

A method source belongs under its process, such as
`hydrology/soil/<scientific_name>.f90`. A new process belongs under
`hydrology/` with its domain definitions under `common/types/` and its connection in
`land_step`, `river_step`, or the run lifecycle. CMake lists compiled sources
explicitly. The architecture checker records process ownership in `PROCESS_MODULES`. Each
entry names a public facade and its method/helper modules. Simulation steps
import those facades; methods and helpers share that explicit owner. This
metadata distinguishes processes that share a physical-domain directory.

Scientific implementations import their own helpers, domain types and common
utilities. A new ET method does not call a soil method; its demand travels
through the coordinator. A process that needs calendar information receives
that information explicitly rather than reading a global simulation clock.

## Coupling choices

| Numerical relationship | Architectural expression |
| --- | --- |
| Result needed later in the same evaluation | Coordinator passes it immediately: interception throughfall → soil |
| Flux and next storage constrained jointly | Method returns an accepted solution: MGB soil correction |
| Stable integration requires shorter steps | Coordinator exposes phases: inertial CFL → discharge → continuity |
| Two physical balances exchange water | Explicit transfer with a shared time/area basis and one owner per store |
| Method requires history | Persistent typed memory, with initialization and restart behavior defined |

### Reservoir boundary today and a future full balance

```mermaid
flowchart TD
    SERIES["Current prescribed series<br/>and previous outer discharge"] --> METHOD["reservoirs<br/>release interpolation + storage constraint"]
    TABLE["Prepared volume table, reservoir map<br/>and activation timestep"] --> METHOD
    METHOD --> BOUNDARY["reservoir_boundary<br/>active masks, requested m³/s, maximum m³"]
    BOUNDARY --> ROUTE["Inertial discharge and continuity<br/>hydraulic storage owner"]
    FUTURE["Future operation rules<br/>and explicitly owned reservoir state"] -.-> TRANSFER["Accepted transfer volume<br/>shared by connected balances"]
    TRANSFER -.-> ROUTE
```

Today `prescribed_release.f90` prepares the established bankfull storage cap; it
does not integrate an independent reservoir balance. A future operating-rule
method can require feedback about accepted release, an independent storage
owner, or joint iteration. The coordinator must expose that schedule, and
both connected balances must consume the same accepted transfer. Applying a
next-step release without examining the coupling would introduce a new lag.

The present floodplain infiltration coupling also uses different area/time
bases in the land and hydraulic calculations. Replacing it with a shared
accepted volume is a scientific change, with its own balance and regression
evidence; extracting modules alone does not establish conservation.

## Verification at the boundary

```mermaid
flowchart LR
    UNIT["Method contracts<br/>bounds, accepted balance,<br/>dry/wet and limiting cases"] --> COUPLED["Coordinator contracts<br/>same-step values, history,<br/>substeps and boundary ordering"]
    COUPLED --> BASIN["Both Magdalena routing cases<br/>paired same-compiler output comparison"]
    BASIN --> PERF["Representative runtime<br/>and allocation/threading checks"]
```

`tests/science/process_contracts.f90` covers soil, interception and ET memory;
`reservoir_contracts.f90` covers prescribed boundaries;
`river_coupling_contracts.f90` exercises the actual river coordinator across
multiple hydraulic substeps. These complement the basin regressions. Restart,
reservoir-enabled basin and pseudo-2D coverage remain separate requirements
when changes affect those paths. The [testing guide](../development/testing.md)
provides commands and the supported validation workflow.

## Two additions at different scales

A second soil formulation adds a module and a CMake source under the soil domain.
Its contract returns accepted storage and fluxes. This illustrative dispatch
assumes the same storage and coefficient contract as the existing formulation:

```fortran
case (alternative_method)
    solution = solve_alternative(initial_water, coefficients, inputs)
```

A snow process needs a store, phase partitioning and a declared area basis.
For a formulation where snowmelt reaches soil after canopy interception,
the land coordinator would assemble the current HRU input as follows:

```fortran
snow = solve_snow(previous_snow, snowfall, energy)
soil_input%throughfall = canopy%throughfall + snow%meltwater
```

Each new store needs an initial condition, a restart decision and a balance
test. Add a coordinator test for transfer timing and run both Magdalena cases.

| Future domain | Coupling decision |
| --- | --- |
| Glacier | Track ice and seasonal snow separately and define the area of each melt contribution. |
| Lake | Project directional wind forcing onto hydraulic connections before continuity. |
| Reservoir | Match operating decisions to hydraulic substeps and reconcile requested and accepted releases. |
| Water use | Debit the source and credit irrigation delivery, consumption and return flow on a declared interval. |
| External assimilation | Exchange dated checkpoints externally. Existing files omit ET memory and previous outer discharge. |
