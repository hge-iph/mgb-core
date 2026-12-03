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
   configuration. Reservoir preparation maps dams, terminates the relevant
   routing links and applies constant-area lake volume tables. The runner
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

The implemented data flow is:

```text
config.nml ----------> configuration_io ------> config
                              |
                              +----------------> state calendar
                                                    |
                                                    +--> reservoir date alignment

static files --------> static_input_io --------> attributes + parameters
                              +------------------> selected config
reservoir files -----> reservoir_io ----------> forcing + raw records
                                                       |
                                               runner preparation
                                                       |
                                                       v
                                               reservoir parameters
                              ^
                              |
                       state calendar
meteorological files -> meteorological_io -------> climatology + forcing
hotstart files ------> hotstart_io --------------> state + forcing air temperature

attributes + config + forcing + parameters + state
                              |
                              v
                    catchment and routing
                              |
                              v
                         evolving state
                              |
                              +------> output_io ------> packed records and model outputs
                              +------> hotstart_io ----> hotstart files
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
