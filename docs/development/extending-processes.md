# Extending scientific processes

A process defines a physical responsibility and the values it exchanges with
other balances. A method implements a formulation for that responsibility.
The runner schedules catchment and river calculations. Within a catchment,
`update_catchment` schedules HRU processes, shares energy, converts units and
aggregates the accepted fluxes.

The current implementation uses flat shared-variable modules, explicit
procedure calls and integer method selectors. Process routines adapt shared
arrays to numerical arguments. Equation procedures implement the calculations.
This page describes those current interfaces and the source changes involved
in an extension. The alternative-method and snow examples describe prospective
extensions. The current executable supplies one ET and one soil method, with optional
river forcing and local observation assimilation.

## Entry points and implementation locations

Paths in this page are relative to `src/` unless they name a repository-root
file such as `CMakeLists.txt`.

| Responsibility | Entry point and implementation |
| --- | --- |
| Catchment sequence | `update_catchment` in `hydrology/catchment/catchment.f90` traverses catchments and HRUs, connects process results and updates diagnostics. |
| Radiation | `calculate_net_radiation` in `hydrology/catchment/surface_energy/radiation.f90` supplies options and calendar data to `surface_radiation_balance` in `surface_radiation_balance.f90`. |
| ET demand | `calculate_et_demand` in `hydrology/catchment/surface_energy/evapotranspiration.f90` selects `calculate_penman_monteith` from `penman_monteith.f90`. |
| Interception | `update_interception` in `hydrology/catchment/canopy/interception.f90` supplies the HRU canopy store to `solve_interception` in `storage_capacity.f90`. |
| Soil balance | `update_soil_water_balance` in `hydrology/catchment/soil/water_balance.f90` selects `solve_single_layer` from `single_layer.f90`. |
| Open-water HRU | `update_open_water` in `hydrology/catchment/open_water.f90` supplies runoff and evaporation for the separate water-HRU branch. |
| Terrestrial routing | `route_catchment_runoff` in `hydrology/catchment/runoff_routing.f90` supplies the three stores and residence times to `release_linear_stores`. |
| River network | `run_hydrology_step` in `simulation/runner.f90` selects `route_muskingum_cunge_network` or `route_inertial_flow` from `hydrology/river/`. |
| Local observation assimilation | `discharge_correction_volume` in shared `hydrology/river/assimilation.f90` supplies both methods; stage relaxation lives with inertial storage in `hydrology/river/local_inertial/routing.f90`. |
| Downstream hydraulics | `river_inertial_boundary_conditions` in `hydrology/river/local_inertial/boundary_conditions.f90` evaluates outlet forcing and records physical exchange; inertial routing applies it. |
| Lateral connections | `river_inertial_lateral_connections` in `hydrology/river/local_inertial/lateral_connections.f90` evaluates open/overbank candidates and timestep bounds. |
| Wind stress | `compute_wind_source` in `hydrology/river/local_inertial/wind_stress.f90` projects wind forcing into the momentum source. |

Radiation, interception, open-water accounting and terrestrial routing each
have one implementation and no independent method selector. Their existing
process/method separation provides an insertion point for additional equations.

## Method selection and module registration

The optional `/model/` keys `et_method` and `soil_method` default to 1. Their named constants and defaults live in
`common/vars/config.f90`. `io/configuration_io.f90` validates each ID immediately
after reading the namelist. The process also checks its selector at dispatch.
A new ID reaches its method only when both checks accept it.

```mermaid
flowchart TD
    N[model namelist] --> V[configuration_io validates method ID]
    V --> C[update_catchment]
    C --> P[update_soil_water_balance]
    P --> S{soil_method}
    S -->|1| M[solve_single_layer]
    S -. Additional supported ID .-> A[Alternative soil equations]
    M --> R[Updated soil store and accepted fluxes]
    A -. Same physical exchange .-> R
    R --> C
```

A compatible second soil method touches these locations.

| Location | Extension responsibility |
| --- | --- |
| `hydrology/catchment/soil/<scientific_name>.f90` | Defines the alternative equations, numerical arguments and explicit intents. |
| `common/vars/config.f90` | Declares a distinct named method ID. The existing default remains the baseline unless the change explicitly selects a new default. |
| `io/configuration_io.f90` | Accepts the additional ID and validates its namelist options. The existing `soil_method` key already carries the selection. |
| `hydrology/catchment/soil/water_balance.f90` | Imports the new routine, gathers its state/coefficients and adds its dispatch case. |
| `CMakeLists.txt` | Adds the implementation file to `MGB_HYDROLOGY_SOURCES`. |
| `scripts/check_fortran_architecture.py` | Adds the method module to the `soil_water_balance` entry in `SCIENCE_CALLS`, which also classifies it as hydrology. |
| Tests and references | Exercises the new equations, configuration selection, accepted exchanges and any changed scientific behavior. |

For example, an additional named constant can be declared as follows.

```fortran
integer(int32), parameter :: alternative_soil_method = 2
```

The corresponding configuration validation can accept both named IDs.

```fortran
select case (soil_method)
case (single_layer_method, alternative_soil_method)
case default
    error stop 'Unknown soil_method'
end select
```

New coefficient fields are read and checked in their input reader and
scientific preparation path. For example, the runner validates WC after
redistribution establishes the active soil HRUs.

The process then imports the new equation routine with `use ..., only:` and
selects it in a second `case`. `SCIENCE_CALLS` contains module names. A method
module named `soil_alternative` would be an additional dependency of
`soil_water_balance` alongside `soil_single_layer`.

The checker verifies project imports, placement, visibility, storage and cycles.
It records allowed module dependencies, while focused tests establish that the
selected routine executes with the intended inputs and timing. Its source
contains the supported policy; a new dependency becomes part of that policy
when the extension needs it.

### Worked dispatch addition for the existing soil exchange

For an illustrative module `soil_alternative` exposing
`solve_alternative_soil`, a second case can use the same single-store
numerical interface as `solve_single_layer`. The process imports the new
routine and selector constant.

```fortran
use soil_alternative, only: solve_alternative_soil
use config, only: alternative_soil_method
```

The additional case inside the process's existing `select case` supplies
the current HRU storage and the corresponding subbasin coefficients.

```fortran
case (alternative_soil_method)
    call solve_alternative_soil( &
        & p, &
        & et_soil, &
        & soil_water_storage(i_catch, i_hru), &
        & real(max_soil_water_storage(i_sub, i_hru), real64), &
        & real(b_arno(i_sub, i_hru), real64), &
        & real(subsurface_conductivity(i_sub, i_hru), real64), &
        & real(groundwater_conductivity(i_sub, i_hru), real64), &
        & real(lambda_brooks_corey(i_sub, i_hru), real64), &
        & d_sup, &
        & d_int, &
        & d_bas, &
        & cap, &
        & real(capillary_threshold_fraction(i_sub, i_hru), real64), &
        & d_infil, &
        & model_timestep, &
        & routing_method(i_catch) /= 0, &
        & real(catchment_area(i_catch), real64), &
        & real(floodplain_infiltration_rate(i_sub, i_hru), real64), &
        & current_flooded_area(i_catch), &
        & subsurface_drainage_timescale)
```

This fragment assumes the alternative implements that complete argument list,
including the kinds and intents described below. The existing process already
sets `cap` from `max_capillary_flux` before dispatch. Its selected method
returns every output and the updated store. A method needing different
coefficients or multiple stores extends this adapter and its state lifecycle
explicitly.

The configuration test then supplies `soil_method=2` in the real namelist and
checks a result that distinguishes the new equations from method 1. Its
invalid-ID cases follow the revised supported set. The existing
`tests/model_settings/test_model_settings.py` currently expects 2 to be
rejected, so that expectation changes with the new implementation.

## Soil exchange and accepted fluxes

`update_soil_water_balance` currently has this public argument list.

```fortran
subroutine update_soil_water_balance( &
    & i_catch, &
    & i_sub, &
    & i_hru, &
    & p, &
    & et_soil, &
    & d_sup, &
    & d_int, &
    & d_bas, &
    & cap, &
    & d_infil)
```

The three indices are `integer(int32)`. The physical arguments are
`real(real64)`. The process reads coefficients at `(i_sub, i_hru)` and passes
`soil_water_storage(i_catch, i_hru)` from `state` by reference to the selected method.
The method updates that HRU's storage during the call. The caller then reads
its updated value for aggregation.

| Value | Meaning at the process boundary |
| --- | --- |
| `p`, input | Throughfall from the current HRU canopy calculation, mm per outer step. |
| `et_soil`, input/output | ET demand after canopy energy sharing on entry, accepted soil ET on return, mm per outer step. |
| `d_sup`, output | Accepted surface runoff, mm per outer step. |
| `d_int`, `d_bas`, outputs | Accepted subsurface and groundwater drainage, mm per outer step. |
| `cap`, output | Capillary rise credited to soil, mm per outer step. The later groundwater debit is limited by available storage. |
| `d_infil`, output | Floodplain infiltration credited to soil on the HRU area basis, mm per outer step. |
| `soil_water_storage(i_catch, i_hru)` | Updated storage in mm, mutated through the method argument. |

The numerical method `solve_single_layer` receives `p`, `et_soil`, `w`, `wm`,
`b`, `k_int`, `k_bas`, `lambda`, `d_sup`, `d_int`, `d_bas`, `cap`, `wc`,
`d_infil`, `dt`, `flood_coupled`, `area_catch`, `k_inf`, `flooded_area` and
`subsurface_drainage_timescale`, in that order. Its source declarations give
the full argument contract.

The coefficients are stored as `real32` in `parameters` and converted to
`real64` at dispatch. `dt` remains `real32` seconds and
`subsurface_drainage_timescale` remains `real32` days. Catchment and flooded
areas enter as `real64` km². Conductivities and maximum capillary rise are
supplied in mm/day. The method converts rates to depths using `dt/86400`.
In particular, `cap` enters the equation procedure as a maximum daily rate
and leaves as an accepted depth. Applying a second timestep conversion in the
process or caller would alter the exchange.

The single-layer method combines variable-area runoff, drainage, capillary
rise and floodplain infiltration with an iterative water-availability
correction. It adjusts ET and outgoing fluxes together with storage. A
compatible alternative supplies its final accepted store and fluxes before
`update_catchment` consumes them. Separate corrections in the caller would
need a defined rule for revising every affected flux. The existing method
also has a dry-soil fallback that sets storage to 0.001 mm after exhausting
its outgoing-flux corrections; that behavior is visible in `single_layer.f90`.

After the call, `update_catchment` converts each accepted runoff depth to a
contribution in m³/s using the catchment area, HRU percentage and outer-step
duration. Generated volumes enter the corresponding terrestrial stores in
HRU order. Capillary rise accumulates as a groundwater debit. After the last
active HRU, `route_catchment_runoff` applies that debit and releases the three
linear stores. If the accumulated capillary debit exceeds groundwater storage,
the existing calculation warns and clamps that store to zero. It keeps the
soil credit already applied. This limit can produce a difference between the
soil credit and groundwater debit. A conservative shared-transfer extension
would define the accepted amount before applying both updates.

Keeping this order makes the current storage and diagnostic updates reproducible.

### A method with additional soil stores

A multilayer method needs a defined relationship between its layer stores and
`soil_water_storage`, which ET stress and diagnostics currently consume.
It also needs a definition of aggregate capacity, accepted ET extraction,
saturation, groundwater exchange and floodplain infiltration. The process can
adapt its internal stores to that exchange, or the callers can adopt an
explicitly revised interface.

Persistent layer water belongs in `common/vars/state.f90`, with allocation,
deallocation and scientific initialization. Layer coefficients belong in
`parameters`, geometric attributes in `attributes` and input series in
`forcing`. New dimensions and selectors belong in `config`. The runner
schedules input reading and preparation before initialization.

A changed soil model can require changes to the canopy/ET coupling or total
water storage as well as a new kernel. Those changes are part of the method's
scientific contract and receive their own balance and regression evidence.

## ET, interception and energy sharing

The current HRU evaluation order is radiation, ET demand, interception, soil
energy sharing, then soil or open-water accounting. `calculate_et_demand`
receives numerical weather, radiation, vegetation and soil values. It supplies
the selected ET method with the timestep and stress threshold from `config`
and `et_resistance_factor` from `state`.

`calculate_penman_monteith` returns potential wet-canopy evaporation,
potential open-water evaporation and soil ET demand as `real64` mm per outer
step. It receives net radiation in MJ/m²/day, latent heat in MJ/kg, pressure
and vapour pressures in kPa, temperature in °C, wind in m/s and vegetation
resistance in s/m. Its soil moisture and capacity arguments are mm.

`update_interception` passes the HRU canopy store and precipitation to
`solve_interception`. Both are `real64` mm and both are modified in place.
Precipitation leaves the call as throughfall. The other results are accepted
canopy evaporation in mm per step and the dimensionless remaining-energy
fraction `f_et`. The coordinator multiplies soil ET demand by `f_et`, then
the soil method can reduce that demand further to respect available water.
For soil HRUs the coordinator records the final accepted ET. Open-water HRUs
follow a separate branch, which assigns `et_total = et_int_pot` and handles
water evaporation separately.

An alternative ET method supplies demands at that point in the sequence.
An alternative canopy method supplies throughfall, next canopy storage,
accepted evaporation and a compatible energy fraction together. New energy
or aerodynamic assumptions can require changes to both interfaces. The
current canopy formula divides by potential canopy evaporation when forming
`f_et`; zero potential demand needs an explicit behavior in a new formulation.

The resistance factor is one `real64` scalar for the run. It starts at zero
in `initialize_catchment`, carries between HRUs and catchments, and persists
across timesteps. Some Penman–Monteith branches retain its prior value.
Independent HRU execution or a per-HRU memory layout would change that
behavior. A new method defines whether it shares that carry, owns additional
memory or deliberately changes the stress calculation.

## Additional catchment process

A new process adds a physical exchange to the HRU sequence or another declared
scale. Its interface identifies its incoming water or energy, persistent
stores, accepted outgoing transfers, units, area basis and evaluation time.
Its equation module lives beneath its process directory, and its process
entry point supplies the relevant shared state and coefficients.

For a snow process, one possible design partitions forcing precipitation
before liquid canopy interception, updates snow storage and melt, then supplies
meltwater to soil after interception. Its placement can be expressed as follows.
Dashed arrows describe the proposed process connections.

```mermaid
flowchart TD
    F[Current precipitation and meteorology] -.-> P[Rain and snowfall partition]
    P -. Liquid rain .-> C[Existing canopy interception]
    P -. Snowfall .-> S[Snow storage and melt]
    C --> T[Liquid throughfall]
    S -. Accepted meltwater .-> T
    T --> B[Soil or open-water balance]
```

That design establishes how snowfall interacts with the canopy, whether melt
passes through interception, and how snow uses radiation already used by ET.
The implemented process would make those choices explicit. Its meltwater is
added once to the liquid soil input, and its snow store is debited by that
same accepted depth. A cold timestep can retain snowfall, a warm timestep can
release stored water and a disabled process can pass precipitation through
with zero melt and sublimation.

The hydraulic precipitation exchange needs a matching decision.
`update_catchment` currently assigns `throughfall(i_catch) = p` after the
HRU loop, so the last active HRU supplies that exchange. Adding melt directly
to `p` would also add it to the precipitation consumed by inertial continuity.
A separate liquid-soil input can carry melt while preserving the existing
throughfall exchange. A design that sends melt to inundated area as well
defines that volume and area explicitly, with a test for double counting.

The affected implementation locations are concrete.

| Location | Process addition |
| --- | --- |
| `common/vars/` | Declares new snow state, coefficients or forcing arrays in the namespace matching their lifetime. |
| Input readers and runner preparation | Load new file data, validate raw records, apply scientific preparation and establish initial stores. |
| `hydrology/catchment/<process>/` | Defines the process entry point and equations with explicit numerical arguments. |
| `hydrology/catchment/catchment.f90` | Calls partitioning and balance at the selected points and passes accepted liquid water to subsequent processes. |
| Diagnostics and hotstart I/O | Include the new store in water totals, reset and accumulate process diagnostics, and define restart representation. |
| CMake and architecture checker | Compile the files and allow the `catchment` → process → method imports in `SCIENCE_CALLS`. |
| Tests | Exercise storage bounds, water/energy balance, activation, accumulation, transfer timing and restart behavior. |

HRUs with percentage below 0.0001 are skipped. Catchments outside the
configured subbasin range skip the HRU balance. Observation sites retain
their land calculations.
The soil path uses capacity above 0.001 mm; the other branch accounts for
open-water HRUs. An added process declares how it participates in those
filters and branches, and how its diagnostics reset each outer step.

A catchment-wide process evaluates once per catchment. A reach process
changes a river boundary or storage at the appropriate hydraulic phase.
A process that acts over every hydraulic substep enters the river method's
schedule so continuity receives its accepted boundary in the same substep.

## Alternative river method

The runner owns scientific setup and catchment–river sequencing. Readers
supply raw data, followed by catchment redistribution and active-soil
validation. Enabled boundary, assimilation, lateral-connection and wind inputs
are loaded after routing topology and geometry are prepared.

Routing selection lives in `simulation/runner.f90`. `prepare_simulation`
overrides the per-catchment routing flags read from `mini.gtp` with the global
mode. It always prepares Muskingum parameters and additionally prepares
floodplain topology/tables in inertial mode. The inertial initializer reads
reference discharge, geometry and those prepared tables. `run_simulation` establishes method initial state and loads configured hotstarts.
`run_hydrology_step` performs the outer-step sequence.

River methods have separate `local_inertial/` and `muskingum_cunge/`
directories. Their allowed imports are recorded in `SCIENCE_CALLS`, and
`RIVER_PATHS` records exact module locations. A new method defines its own
location and dependencies while common series and discharge-assimilation
code remains independent of method implementations.

A routing extension therefore includes its input/preparation calls,
initialization, network integration and output exchanges. The current flags
are binary. Several consumers test `routing_method == 1` or `== 0`, soil
floodplain coupling tests nonzero, and `inertial_catchment_count` is the sum of
the flags. The runner currently treats a global mode other than 1 as
Muskingum during setup. Supporting a third mode requires a consistent decision
at those sites, including water-HRU treatment and applicability of the optional river extensions.

Muskingum shifts the previous lateral boundary before its network update.
The runner refreshes `catchment_q_current` from the groundwater, subsurface
and surface flows afterward. Inertial routing receives that refreshed sum
before substepping. A new method defines which current and previous boundaries
it consumes, which discharge and storage arrays it writes, and how those arrays
reach `pack_model_outputs`, hotstart I/O and the next outer step.

The inertial method selects a CFL interval, truncates it at the outer-step
boundary, evaluates channel and lateral candidates, accepts available-water
transfers and updates continuity. Hydraulic outlet forcing enters the
momentum/flux phase. Local assimilation enters continuity before stage and
flooded area are interpolated. Moving those evaluations to the
outer-step boundary would change the integration schedule.

## River forcing and shared transfers

Observed release hydrographs use local discharge assimilation. Downstream
hydraulic stage/discharge conditions have their own input and integration
route. The [assimilation](../model/river-assimilation.md) and
[boundary](../model/river-boundaries.md) references define these exchanges,
series interpretations and accounting. Corrections enter continuity as signed
lateral water. The local controller retains accepted flow during observed
updates and holds its estimate through incomplete observation windows.

A new operating rule may need incoming discharge, head, evaporation, target
storage, withdrawals or feedback about accepted release. The process supplies
those inputs and defines any persistent memory. If a separate reservoir store
is introduced, one owner updates each physical store and both connected
balances use the same accepted transfer volume over the same interval.
Joint iteration or hydraulic feedback enters the substep schedule explicitly.

Floodplain infiltration also has a timing and area contract. Soil uses flooded
area at the beginning of the outer step. The catchment aggregates infiltration
for the hydraulic calculation, which debits it using evolving flooded area
during substeps. Equal integrated soil credit and river debit are not guaranteed
by that formulation. Replacing it with a shared accepted volume is a scientific
coupling change with separate balance and regression evidence.

## State, initialization, output and restarts

Allocation establishes array extents. Scientific initialization establishes
values. The runner loads a configured hotstart after the normal initializers,
so restored stores override the cold-start values. A method with new memory
needs defined initial values before its first evaluation.

The current water-balance hotstart uses a packed `real32` vector with a fixed
field order and a `state_variable_count` expression in both reader and writer.
The inertial file contains nine `real64` arrays. A new persistent store needs
a matching reader/writer representation and a documented compatibility
decision for existing files. Adding an array to `state` alone leaves it outside
the restart payload. The [I/O reference](../architecture/io-reference.md#hotstarts)
describes the current records.

ET resistance carry and retained outer discharge history are currently omitted
from the binary hotstarts. Local assimilation retains flow, PI residual,
observation count and absolute sample time in its text companion. Lateral
connections retain accepted discharge in a companion matched by ID and
geometry. A new method's restart equivalence includes its own history as well
as its physical stores.

`pack_model_outputs` converts scientific values to serialization buffers.
The runner records rounded discharge history during scientific advancement.
A new method uses scientific stores and exchange arrays for future evaluation.
Its diagnostics define reset and accumulation times, precision and contribution
to total water storage. The output-independence contract exercises repeated
packing between physical steps.

## Verification at each boundary

| Scope | Evidence provided by current tests and an extension |
| --- | --- |
| Equation method | `process_contracts` checks wet, dry, saturated and subdaily soil balances, canopy storage/energy sharing and ET carry. An additional method supplies corresponding limiting cases and accepted-flux checks. |
| Configuration and preparation | `model_settings` checks defaults, invalid values, coefficient effects, raw HRU data, redistribution and active-soil validation. A new selector is exercised through the actual namelist reader and dispatch. |
| River inputs and state | `model_settings` checks independent hydraulic/assimilation inputs, observation windows, available-water response and controller restart. The regression harness checks input migration. |
| Coupled timing | `river_coupling_contracts` exercises production inertial routing, local correction volumes and water balance. New exchanges receive a same-interval transfer check in the existing coverage. |
| Serialization independence | `output_independence_contracts` compares two three-step trajectories with repeated output packing in one run. |
| Basin behavior | Both Magdalena cases and paired same-compiler outputs exercise the selected existing methods. Optional river extensions and hotstarts are disabled in those fixtures. |

Focused coverage extends the existing CTest registrations. This branch retains
eight registrations with the retired reservoir test removed; disposable
feature investigations belong in `runs/`.

A new method's scientific tests select it explicitly. Default-method basin
regressions alone exercise the defaults. New process coverage includes its
active and disabled behavior, balances at its actual area/time scale and any
new restart or parallel-execution behavior. The [testing guide](testing.md)
provides reference commands and describes the bounds of existing coverage.
