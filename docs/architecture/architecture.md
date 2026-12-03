# Architecture overview

The runner schedules forcing, checkpoints and output. For each outer timestep
it calls `advance_hydrology` in `src/hydrology/coupling.f90`. This routine
advances catchments, advances the river, and records inertial discharge for
reservoir interpolation in the following interval.

```mermaid
flowchart TD
    MAIN[main] --> R[run_simulation]
    R --> IO[Read forcing and write records]
    R --> C[advance_hydrology]
    C --> L[update_catchment]
    C --> H[advance_routing]
    L -->|Current lateral flows and floodplain exchanges| H
    H -. Flooded area at next outer step .-> L
```

| Source | Responsibility |
| --- | --- |
| `simulation/` | Application startup, run lifecycle and calendar |
| `hydrology/catchment/` | HRU processes and terrestrial runoff routing |
| `hydrology/river/` | Network integration and reservoir operations |
| `common/vars/` | Flat `attributes`, `config`, `forcing`, `parameters` and `state` modules |
| `common/date_time.f90` | Calendar conversion and date handling |
| `io/` | Configuration, model inputs, outputs and restart files |

[Execution and data flow](execution-and-data-flow.md) describes the sequence
within an interval. [Extending scientific processes](../development/extending-processes.md)
identifies where an alternative method or an additional process enters the model.
