# Architecture overview

The runner owns model preparation, routing-dependent setup, catchment–river
sequencing, forcing, checkpoints and output. For each outer timestep its
`run_hydrology_step` calls the catchment balance, executes the selected river
schedule and records rounded inertial discharge for the following interval.

`src/hydrology/catchment/catchment.f90` contains the HRU sequence. The process
entry points beneath `catchment/` select equations and supply their inputs.
The river methods own their internal substeps and forcing and observation timing.

```mermaid
flowchart TD
    MAIN[main] --> P[runner preparation]
    P --> IO[Read raw inputs]
    P --> S[Prepare catchments and river forcing]
    P --> R[run_timestep_loop]
    R --> F[Read forcing]
    F --> H[run_hydrology_step in runner]
    H --> L[update_catchment]
    H --> M[Selected river method]
    L -->|Lateral flows and floodplain exchanges| M
    M -. Flooded area at next outer step .-> L
    H --> O[Pack and write output]
```

| Source | Responsibility |
| --- | --- |
| `simulation/` | Application startup, scientific preparation, coupling, run lifecycle and calendar |
| `hydrology/catchment/` | HRU processes and terrestrial runoff routing |
| `hydrology/river/` | Network integration, observation assimilation, downstream conditions and inertial wind stress |
| `common/vars/` | Flat `attributes`, `config`, `forcing`, `parameters` and `state` modules |
| `common/date_time.f90` | Calendar conversion and date handling |
| `io/` | Configuration, model inputs, outputs and restart files |

[Execution and data flow](execution-and-data-flow.md) describes the sequence
within an interval. [Extending scientific processes](../development/extending-processes.md)
identifies where an alternative method or an additional process enters the model.
