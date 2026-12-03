# Execution and data flow

`main` reads configuration, allocates the five shared variable namespaces and
calls `runner` for preparation and simulation. Readers decode model files;
the runner applies scientific preparation and schedules catchment and river
calculations. Each river method owns its integration schedule.

## Execution lifecycle

1. `prepare_simulation` loads raw catchment inputs, derives reference discharge,
   selects outlets and applies geometry floors. Inertial mode redistributes
   open-water HRUs before active-soil validation. Static I/O also loads
   substitution-flow series. The runner selects the routing method, loads
   floodplain input when required, and prepares catchment and river parameters.
2. Enabled boundary and wind readers load their definitions and independent
   series after routing topology is prepared. MC validation rejects external
   stage and negative discharge. Meteorological inputs are then opened.
3. `run_simulation` opens outputs and initializes catchment and river state.
   A configured hotstart overrides initialized state. The outer loop refreshes
   meteorology, advances hydrology, writes boundary flux diagnostics, then packs
   and writes model output. Rounded inertial discharge history is updated by
   the runner after routing.
4. The runner writes configured final hotstarts and closes model and forcing
   files. `main` deallocates shared storage and closes the log.

Hotstart modes retain the legacy behavior. Read mode 1 restores both binary
payloads. Write mode 1 writes after the loop; mode 2 loads the schedule and
writes at the start of every timestep; mode 3 writes at the start of every
step and after the loop. The loaded mode-2 schedule is currently unused.

## Shared-state flow

| Input or calculation | Stored values |
| --- | --- |
| Configuration reader | Options in `config` and starting calendar in `state` |
| Static readers and runner preparation | Geometry in `attributes`, coefficients and prepared tables in `parameters` |
| Boundary and wind readers | Packed series and boundary definitions in `forcing`, wind mappings in `parameters` |
| Meteorological reader | Climatology and current forcing in `forcing` |
| Catchment and river methods | Physical state and diagnostics in `state` |
| Output packing | Completed single-precision serialization records in `state` |

Each independent series has offsets and counts into packed time/value arrays.
Pure series calculations receive numerical arrays. The shared boundary helper
reads definitions and records requested volumes; routing records the actual
connection volumes. All three volume records retain their existing text format.

## Scientific handoffs

The catchment sequence connects radiation and ET demand, interception, soil or
open-water balance, weighted diagnostics and terrestrial linear-store routing.
The ET resistance factor carries across active HRUs and catchments. The last
active HRU supplies throughfall at the established single precision. All active
catchments retain their land calculations, including prescribed-flow sites.

```mermaid
flowchart TD
    R[runner resets interval diagnostics] --> C[Catchment balance]
    C --> M{Routing method}
    M -->|MC| N[Shift prior lateral history and route network]
    N --> S[Refresh lateral flow]
    M -->|Inertial| L[Refresh lateral flow and select interval wind]
    L --> T[Choose CFL interval including external stage]
    T --> B[Evaluate substep mean discharge and starting stage]
    B --> Q[Momentum, wind and Froude limit, then discharge prescription]
    Q --> D[Accumulate connection volumes]
    D --> V[Continuity, zero clipping and prescribed bankfull cap]
    V -->|Time remains| T
    V -->|Complete| H[Runner records rounded discharge history]
    S --> O[Write diagnostics and pack output]
    H --> O
```

MC preserves legacy interior reach history. A controlled outlet supplies its
integrated prescribed mean to the receiving recurrence while preserving other
tributary contributions. Its reported outgoing discharge is the prescribed
point value at the outer interval end.

Inertial discharge prescriptions override the momentum result even for dry
storage. Stage prescriptions supply external downstream elevation. The land
balance consumes flooded area at outer-interval start; continuity applies
vertical fluxes over the evolving area during each substep. Binary restart
payloads retain their historical contents and precision.
