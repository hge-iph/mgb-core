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
extension. ET and soil dispatch use integer identifiers and `select case`
in their facades. The routing facade owns method selection and exposes network
advancement and hydraulic phases. Its coordinator retains their numerical
schedule and accepted river transfers. The current architecture uses explicit procedure calls, rather than
an inheritance hierarchy or a dynamically registered plugin system.

| Process | Interface and current method |
| --- | --- |
| Evapotranspiration | `evapotranspiration.f90` → `penman_monteith.f90`; `et_method = 1` |
| Soil | `water_balance.f90` → `single_layer.f90`; `soil_method = 1` |
| River routing | `channel_routing.f90` → `muskingum_cunge.f90` or `local_inertial.f90`; global `routing_mode` |

The ET and soil selectors are optional keys in the `/model/`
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

### Prescribed boundaries and future reservoir operations

```mermaid
flowchart TD
    SERIES["General discharge / external stage series"] --> METHOD["Routing boundary evaluation<br/>exact discharge integral, start-time stage"]
    METHOD --> PROPOSAL["Channel and lateral momentum candidates"]
    PROPOSAL --> ACCEPT["Shared donor acceptance<br/>same accepted transfer at both endpoints"]
    ACCEPT --> ROUTE["Continuity<br/>one owner for river storage"]
    FUTURE["Future operation rules<br/>explicit operating state"] -.-> METHOD
    ACCEPT -. "Accepted release feedback" .-> FUTURE
```

The boundary formulation replaces reservoir-specific prescribed releases.
River continuity owns storage; boundary conditions supply outgoing discharge
or external stage without a second storage update or bankfull cap. A future
operating-rule process can require feedback about accepted release, separate
owned storage, or joint iteration. Its coordinator contract must specify that
schedule and share accepted transfer volumes between connected balances.
Rating curves, offsets, forecast orchestration and missing-data preparation
remain external to the present implementation.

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
`boundary_contracts.f90`, `wind_contracts.f90`, and
`connection_contracts.f90` cover the new helpers. `river_coupling_contracts.f90`
and `river_extensions_contracts.f90` exercise the actual coordinator across
hydraulic substeps, joint donor limits and connection restart continuation.
The executable integration test covers all new input adapters and restart
lifecycle. Complete land/ET restart equivalence and dormant legacy pseudo-2D
behavior remain separate requirements. The [testing guide](../development/testing.md)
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
| Lake | Extend the existing directional channel wind source with additional geometry or momentum formulations when needed. |
| Reservoir | Match operating decisions to hydraulic substeps and reconcile requested and accepted releases. |
| Water use | Debit the source and credit irrigation delivery, consumption and return flow on a declared interval. |
| External assimilation | Exchange dated checkpoints externally. Existing files omit ET memory and previous outer discharge. |
