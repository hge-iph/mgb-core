# Execution and data flow

The simulation layer coordinates preparation, timestep execution, and
shutdown. Hydrology and I/O exchange values through the five shared variable
namespaces described under
[Components and dependencies](components-and-dependencies.md).
The [legacy routine and flow mapping](../migration/routines-and-flow.md)
connects this lifecycle with the pre-refactor entry points.

## Execution lifecycle

The application has three visible phases:

1. **Prepare.** `main.f90` opens the log, reads `config.nml`, allocates the five
   shared variable namespaces, and calls `prepare_simulation`. The runner
   calls `prepare_catchment_inputs` to load raw data, derive reference flow
   and outlets, apply length floors, redistribute water HRUs for inertial
   routing and validate WC for the resulting active soil HRUs. Static input
   loading initially reads a routing value for each catchment from `mini.gtp`.
   The runner then replaces the entire `routing_method` array with the global
   `routing_mode`; the current executable therefore runs all catchments with
   one routing method. Catchment time-of-concentration and Muskingum-Cunge
   parameters are calculated for every run. Floodplain input and inertial
   topology/table preparation occur only in inertial mode. Meteorological
   inputs are then opened.
2. **Run.** `run_simulation` opens outputs. For inertial routing it clears the
   reservoir map and, when reservoir substitution is enabled, reads reservoir
   configuration. For nonempty lists, the simulation flag controls dam mapping
   and routing-link changes. The independent lake-treatment flag controls
   constant-area lake tables. The runner
   loads outflow records when a dam is simulated and initializes the series
   activation steps. Catchment and Muskingum-Cunge state are initialized for
   every run;
   inertial state is additionally initialized when inertial catchments are
   present. A configured hotstart is read after these initializers. The
   scientific order within the timestep loop is documented under
   [Model processes and numerical assumptions](../model/model-processes.md).
3. **Finish.** Write modes 1 and 3 produce a final hotstart. The runner closes
   model outputs and meteorological inputs, then returns to `main.f90`, which
   deallocates the shared namespaces, reports elapsed time, and closes the log.

Hotstart calls are controlled by their configuration values, not by the
routing mode. A read restores both the water-balance payload and the inertial
payload. Write mode 1 writes only after the loop; mode 2 reads
`hotstart_schedule.txt` and calls the writer at the beginning of every
timestep; mode 3 writes at the beginning of every timestep and again after the
loop. The loaded mode-2 schedule is not currently consulted by the timestep
loop or writer. Each write emits both payloads.

## Shared-state flow

The I/O modules populate more than one shared namespace. Configuration I/O
writes configuration values and the initial calendar state. Static input I/O
populates raw attributes and parameters and sets selected configuration values.
It converts input slope units to the model units. The runner derives reference
discharge, outlets and geometry floors after reading. Reservoir I/O returns raw
configuration records and loads substitution flows and reservoir outflows into
`forcing`. It reads the calendar from `state` to align observations. The
runner passes the configuration records to reservoir preparation, which updates
the dam map, routing links and lake tables. Meteorological I/O loads
climatology and refreshes the current forcing arrays. Hotstart I/O restores `state` and the retained air
temperature in `forcing`. Output I/O packs scientific values into the
single-precision serialization buffers in `state` and writes the records.

The data flow distinguishes loaded records from prepared scientific values.

```text
config.nml -----------> configuration_io -> config + initial state calendar
static files ---------> static_input_io --> raw attributes + parameters
                                                |
                                                v
                                       runner catchment preparation
                                                |
                                                v
                                       prepared geometry + parameters

reservoir_config.txt -> reservoir_io ------> temporary flags + catchment lists
                                                |
                                                v
                                       runner -> reservoir preparation
                                                |
                                                v
                                       dam map + routing links + lake tables

reservoir_outflow.txt -> reservoir_io -----> forcing, aligned to state calendar
meteorological files -> meteorological_io -> climatology + current forcing
hotstart files -------> hotstart_io -------> state + retained air temperature

attributes + config + forcing + parameters + state
                          |
                          v
                 runner and hydrology
                          |
                          v
                    updated state
                          |
                          +--> pack_model_outputs -> output records
                          +--> hotstart_io -------> restart records
```

The direct module-variable exchange is intentional. Narrow `only:` lists show
and constrain each procedure's coupling while avoiding wrapper types or a
whole-model storage object.

## Scientific handoffs

```mermaid
flowchart TD
    W[Read current forcing] --> E[Radiation and ET demands for one HRU]
    E --> I[Interception]
    I -->|Throughfall and remaining energy| S{Soil capacity above 0.001 mm?}
    S -->|Yes| B[Selected soil balance]
    S -->|No| O[Open-water accounting]
    B --> A[Weight contributions and update catchment stores in HRU order]
    O --> A
    A -->|After last active HRU| C[Capillary debit and linear-store releases]
    C --> R[River routing]
```

The ET resistance factor carries between HRU evaluations, including across
catchments and timesteps. The soil method returns actual ET after its storage
correction. The catchment calculation exports the last active HRU's throughfall
at the established single precision. Skipped catchments retain the current
precipitation as their throughfall.

```mermaid
flowchart TD
    R[run_hydrology_step in runner] --> C[Catchment balance]
    C --> M{Routing mode}
    M -->|Muskingum-Cunge| MC[Shift previous lateral boundary and route the network]
    MC --> S[Refresh total lateral flow]
    M -->|Local inertial| L[Sum lateral components]
    L --> T[Choose CFL interval and truncate at outer-step end]
    T --> Q[Momentum and Froude limiter then prescribed release]
    Q --> V[Continuity then volume cap then stage and flooded area]
    V -->|Time remaining| T
    V -->|Interval complete| H[Record rounded discharge history]
```

The land balance uses flooded area at the beginning of the outer step.
Inertial continuity applies the vertical flux over the evolving flooded area
in each substep. The hotstart payload omits the ET resistance factor and
previous outer discharge. First-step reservoir interpolation requires a
defined starting discharge to be reproducible.

## Production call sequence

The source entry points below identify where lifecycle work and numerical
work occur. Names in parentheses identify the implementation module when the
procedure is in another file.

```text
main
  read_model_configuration
  allocate_config / allocate_forcing / allocate_attributes
  allocate_parameters / allocate_state
  prepare_simulation (runner)
    prepare_catchment_inputs
      read_catchment_inputs (static_input_io)
      derive reference discharge and outlets, apply reach-length floors
      redistribute_open_water_hrus, for inertial routing
      validate_active_soil_parameters
    read_substitution_flows, when configured
    read_climatology
    set routing flags and inertial catchment count
    read_floodplain_inputs, for inertial routing
    calculate_catchment_time_of_concentration (catchment)
    calculate_muskingum_cunge_parameters (river_muskingum)
    prepare_inertial_routing, for inertial routing
    open_meteorological_inputs
  run_simulation (runner)
    open_model_outputs
    initialize_reservoir_state, for inertial routing
    prepare_reservoir_inputs, when inertial reservoir substitution is enabled
      allocate_reservoir_forcing
      read_reservoir_configuration (reservoir_io)
      prepare_reservoir_routing (reservoirs)
      read_reservoir_outflows, when a dam is simulated
      initialize_reservoir_series, after the outflow read
    initialize_catchment
    initialize_muskingum_cunge_routing
    initialize_inertial_routing, when inertial catchments are present
    read_hotstart, when configured
    read_hotstart_schedule, for write mode 2
    run_timestep_loop
      checkpoint at step start, for write modes 2 and 3
      set calendar and preserve previous air temperature
      read_meteorological_forcing
      run_hydrology_step
        update_catchment
        route_muskingum_cunge_network, for mode 0
        refresh catchment_q_current from component discharges
        route_inertial_flow, when inertial catchments are present
        record previous_outer_discharge for inertial routing
      pack_model_outputs / write_model_outputs
      advance Julian day
    final checkpoint, for write modes 1 and 3
    close_model_outputs / close_meteorological_inputs
  deallocate shared arrays, report runtime and close log
```

The catchment sequence skips substituted catchments and subbasins outside
the configured range. HRUs with percentage below 0.0001 are skipped. Each
remaining HRU gathers soil coefficients using its catchment's subbasin,
vegetation using HRU/month/climate region, and weather using catchment index.
Radiation and ET demand precede interception. Soil demand is multiplied by
the remaining canopy energy fraction. Capacity above 0.001 mm selects soil
balance; the other branch performs open-water accounting.

Accepted runoff depths enter terrestrial stores during the HRU loop. The
capillary debit and linear-store releases follow the last HRU. Diagnostic
accumulation uses the accepted ET and storage produced in that evaluation.
These are insertion points for an additional process and dependencies for
an alternative method. The
[extension guide](../development/extending-processes.md) describes both cases.

## Exchange values across the outer step

| Exchange | Producer and consumer |
| --- | --- |
| `precipitation` and local `p` | Meteorological I/O supplies forcing. The HRU sequence copies it to `p`; interception updates the local value to throughfall. The forcing array retains the observed value. |
| `throughfall` | The catchment calculation records the last active HRU's throughfall as `real32` mm per outer step. Inertial continuity uses it as its precipitation term. |
| `groundwater_q`, `subsurface_q`, `surface_q` | Terrestrial routing supplies m³/s. The runner assembles the current lateral boundary after the Muskingum update and before inertial routing. |
| `current_flooded_area` | Hydraulic initialization/routing supplies km². Soil infiltration uses the value at the beginning of the outer step; continuity evolves it within the step. |
| `floodplain_infiltration` | The HRU sequence aggregates accepted soil infiltration into a floodplain-area depth for inertial continuity. The hydraulic debit uses evolving substep flooded area. |
| `potential_open_water_et` | The last active HRU supplies potential evaporation in mm per outer step for hydraulic continuity. |
| `previous_outer_discharge` | The runner rounds completed inertial discharge to `real32` m³/s. Reservoir interpolation reads it during the next outer step. |

## Reservoir preparation and activation

`reservoir_config.txt` contains separate simulation and lake-treatment flags.
A nonempty catchment list identifies its first catchment as the dam. A positive
simulation flag maps that dam to its series column and sets the routing links
of the dam and its direct upstream catchments to -2. An empty list produces
no dam mapping.

A positive lake-treatment flag independently replaces the listed catchments'
upper area table with constant bankfull area and recomputes cumulative volumes.
It can apply even when prescribed dam simulation is disabled. The preparation
retains integer elevation conversion and `real32` increments used by the
existing volume-table calculation.

When at least one dam is mapped, the runner loads the outflow file.
`read_reservoir_outflows` computes the initial offset from the simulation
and first observation dates in whole days. It then reads one row per model
timestep. Later row dates are read without alignment checks, and the reader
performs no subdaily resampling.
`initialize_reservoir_series` records the first strictly positive observation
for each mapped catchment, retaining step 1 if none is positive. Release
interpolation accepts a target greater than -0.01, including zero. The volume
cap uses the activation step. These are distinct tests in the existing method.

Each inertial substep evaluates release after momentum/Froude limiting and
applies the cap after continuity volume accounting, before stage and area
interpolation. A new reservoir formulation can change these exchanges, with
its storage owner, accepted transfers and evaluation schedule made explicit.
