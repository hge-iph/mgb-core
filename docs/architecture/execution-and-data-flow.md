# Execution and data flow

`main` reads configuration, allocates the five shared variable namespaces and
calls `runner` for preparation and simulation. Readers decode model files;
the runner applies scientific preparation and schedules catchment and river
calculations. Each river method owns its integration schedule.

## Execution lifecycle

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
   topology/table preparation occur only in inertial mode. Enabled boundary,
   assimilation, lateral-connection and wind readers load their data after
   routing preparation. Muskingum-Cunge observation validation accepts
   nonnegative discharge. Meteorological inputs are then opened.
2. **Run.** `run_simulation` opens outputs and initializes catchment and
   Muskingum-Cunge state for every run. Inertial state is additionally
   initialized when inertial catchments are present. A configured hotstart
   overrides initialized values and restores the applicable river companions.
   The outer loop refreshes meteorology, advances hydrology, writes boundary
   and assimilation flux diagnostics, then packs and writes model output.
   The runner records completed inertial discharge as rounded outer-step
   history. The scientific order within the timestep loop is documented under
   [Model processes and numerical assumptions](../model/model-processes.md).
3. **Finish.** Write modes 1 and 3 produce a final hotstart. The runner closes
   model outputs and meteorological inputs, then returns to `main.f90`, which
   deallocates the shared namespaces, reports elapsed time, and closes the log.

Hotstart calls follow their configuration values. A read restores both the
water-balance payload and the inertial payload. Write mode 1 writes after the
loop; mode 2 reads `hotstart_schedule.txt` and calls the writer at the beginning
of every timestep; mode 3 writes at the beginning of every timestep and again
after the loop. The loaded mode-2 schedule is not currently consulted by the
timestep loop or writer. Each write emits both binary payloads and the
applicable river state companions. The [I/O reference](io-reference.md#hotstarts)
specifies their compatibility and matching rules.

## Shared-state flow

| Input or calculation | Stored values |
| --- | --- |
| Configuration reader | Options in `config` and starting calendar in `state` |
| Static readers and runner preparation | Geometry in `attributes`, coefficients and prepared tables in `parameters` |
| Boundary, assimilation and wind readers | Packed series, boundary and assimilation definitions in `forcing`, wind mappings in `parameters` |
| Meteorological reader | Climatology and current forcing in `forcing` |
| Catchment and river methods | Physical state and diagnostics in `state` |
| Output packing | Completed single-precision serialization records in `state` |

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

boundaries.txt -------> boundary_io -------> forcing: outlet definitions + series
assimilation.txt -----> assimilation_io ---> forcing: local sites + series
wind_parameters.txt --> wind_io -----------> parameters + direction series
floodplain_connections.txt -> connection_io -> parameters + connection state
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

Each independent series has offsets and counts into packed time/value arrays.
Pure series calculations receive numerical arrays. `river_assimilation`
qualifies local observations and records artificial lateral water.
`river_inertial_boundary_conditions` evaluates hydraulic forcing and records physical
exchange. The inertial solver separately integrates channel and lateral
transfers.

The direct module-variable exchange is intentional. Narrow `only:` lists show
and constrain each procedure's coupling while avoiding wrapper types or a
whole-model storage object.

## Scientific handoffs

The catchment sequence connects radiation and ET demand, interception, soil or
open-water balance, weighted diagnostics and terrestrial linear-store routing.
The ET resistance factor carries across active HRUs and catchments. The last
active HRU supplies throughfall at the established single precision. All active
catchments retain their land calculations, including observation sites.

```mermaid
flowchart TD
    R[runner resets interval diagnostics] --> C[Catchment balance]
    C --> M{Routing method}
    M -->|MC| N[Shift prior lateral history and route network]
    N --> S[Refresh lateral flow]
    M -->|Inertial| L[Refresh lateral flow and select interval wind]
    L --> T[Choose channel and connection CFL interval]
    T --> Q[Channel momentum, hydraulic forcing and lateral candidates]
    Q --> D[Accept transfers and accumulate channel volumes]
    D --> V[Continuity and local assimilation volume]
    V -->|Time remains| T
    V -->|Complete| H[Runner records rounded discharge history]
    S --> O[Write diagnostics and pack output]
    H --> O
```

Muskingum-Cunge applies the observation correction to its local inflow
hydrograph at each substep. Inertial routing applies it to local storage after
the ordinary fluxes. The land balance uses flooded area at the beginning of the outer step.
Inertial continuity applies the vertical flux over the evolving flooded area
in each substep. The binary hotstart payload omits the ET resistance factor
and retained outer-step discharge history. Assimilation and connection
companions preserve their own controller and accepted-momentum state.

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
    read_climatology
    set routing flags and inertial catchment count
    read_floodplain_inputs, for inertial routing
    calculate_catchment_time_of_concentration (catchment)
    calculate_muskingum_cunge_parameters (river_muskingum)
    prepare_inertial_routing, for inertial routing
    read_boundary_data, when enabled
    read_assimilation_data / validate_muskingum_assimilation, when enabled
    read_connection_table, when enabled
    read_wind_data, when enabled
    open_meteorological_inputs
  run_simulation (runner)
    open_model_outputs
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
      write_boundary_fluxes / write_assimilation_fluxes
      pack_model_outputs / write_model_outputs
      advance Julian day
    final checkpoint, for write modes 1 and 3
    close_model_outputs / close_meteorological_inputs
  deallocate shared arrays, report runtime and close log
```

The catchment sequence skips subbasins outside the configured range.
Observation sites retain their normal land calculations. HRUs with percentage below 0.0001 are skipped. Each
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
| `previous_outer_discharge` | The runner rounds completed inertial discharge to `real32` m³/s. The array retains legacy outer-step history; observation updates use separate real64 controller memory. |

## River forcing and correction lifecycle

The runner loads independent downstream and local observation tables after
routing topology and geometry are prepared. `boundaries_enabled` controls
hydraulic outlet records and `assimilation_enabled` controls local observations.
One of each can target the same outlet. Separate IDs, catchment maps and series
banks preserve each role's ownership.

An active downstream stage enters the inertial momentum gradient. An active
downstream discharge supplies a signed outlet exchange request. Missing
instantaneous hydraulic data use the configured slope or bankfull fallback.
[Downstream hydraulic boundaries](../model/river-boundaries.md) describes the
external head, discharge integral and fallback equations.

Local discharge integral feedback and stage storage relaxation request artificial lateral water through continuity. Routing maps stage to target storage and applies the accepted correction. Each station supplies its own response fraction. Both conditions use the routing-substep weight `h/(f*model_timestep+h)` and update on the first available instantaneous observation. Missing observations retain the preceding lateral rate.
[Local observation assimilation](../model/river-assimilation.md) defines the
updates and water-availability treatment.

At each outer interval the runner resets the independent physical and
artificial water ledgers. Routing accumulates substep volumes, and the output
modules write `boundary_fluxes.txt` and `assimilation_fluxes.txt` before ordinary
output packing. The assimilation companion preserves retained flow keyed to series, catchment and condition. Connection companions
preserve accepted face momentum keyed to ID and geometry.
