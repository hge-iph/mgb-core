# Execution and data flow

## Initialization

`main` reads configuration and creates the model data owners. Initialization
allocates catchment, land, meteorological, routing and diagnostic arrays;
reads static basin data and climatology; and prepares routing coefficients.
Enabled `boundary_io` and `wind_io` adapters load their shared timestamped
series and validate target catchments and coverage.

`initialize_state` initializes land and river stores, then restores the
configured binary hotstart when enabled. Cold-start routing retains the
upstream initial-condition calculation. Discharge prescriptions apply during
advancement rather than rewriting cold-start storage.

```mermaid
flowchart TD
    C[Configuration] --> A[Allocate model owners]
    A --> I[Static inputs and climatology]
    I --> P[Routing coefficients and geometry]
    P --> E[General boundaries and wind parameters]
    E --> S[Initialize land and river state]
    S --> H{Hotstart enabled?}
    H -->|Yes| R[Restore existing binary payloads]
    H -->|No| L[Simulation loop]
    R --> L
```

## Outer interval

The runner reads the current atmospheric record, calls `advance_one_step`,
and packs completed outputs. `advance_one_step` evaluates land before river
routing and stores the final river discharge as real32 outer-step history.

`land_step` evaluates surface energy, interception and soil water balance
in established HRU order. Catchment linear stores provide groundwater,
subsurface and surface runoff. Derived throughfall and potential open-water
ET belong to `land_river_exchange`; raw atmospheric precipitation remains
read-only. River flooded area from the previous interval participates in
land/floodplain exchange. Floodplain infiltration and other existing vertical
exchange conventions retain their upstream behavior.

## River advancement

MC advances its network before the coordinator refreshes the common runoff
sum. It retains its own previous/current local runoff history, coefficient
rules, subreach recurrence, component proportions and clipped component
stores. General prescribed outlet discharge replaces the natural result;
other tributaries remain additive at downstream catchments. Each prescribed
substep contributes its integrated mean to the receiving recurrence.

Inertial routing first assembles current local runoff and prepares wind
stress. Each hydraulic substep performs these operations:

1. Compute the channel and external-stage stability bounds and truncate the
   duration at the outer interval end.
2. Evaluate the shared boundary series, integrating discharge over the substep.
3. Calculate momentum with wind, apply the existing Froude limiter, then
   replace discharge at controlled outlets.
4. Accumulate the actual signed transfers and boundary diagnostics.
5. Update continuity, clip negative volume to zero, apply the bankfull cap at
   discharge-controlled catchments, and interpolate stage and flooded area.

The same internal connection flow enters donor and receiver balances.
Discharge remains enforced when its donor lacks water; the retained storage
corrections therefore can add or remove water implicitly. Stage boundaries
supply an external downstream level to momentum rather than resetting the
catchment's own stage. Additional lateral-connection solvers and joint donor
acceptance are outside this branch.

```mermaid
flowchart TD
    L[Land evaluation] --> M{Routing method}
    M -->|MC| N[Network recurrence and prescribed outlet traces]
    M -->|Inertial| P[Local runoff and wind source]
    P --> T[Stability timestep and boundary evaluation]
    T --> Q[Momentum, Froude limiter and exact prescribed Q]
    Q --> V[Continuity, legacy storage corrections and geometry]
    V --> D{Outer interval complete?}
    D -->|No| T
    D -->|Yes| O[Completed diagnostics and outputs]
    N --> O
```

## Hotstart and shutdown

Hotstart scheduling and the existing `runoff_state_DATE.bin` and
`inertial_state_DATE.bin` payloads retain their binary field order and
precision. The hydraulic payload includes its legacy face-discharge slot.
The branch requires no MC or connection text companion. Full land/ET
interrupted-run equivalence remains outside the present validation.

The runner closes forcing and output files after advancement and writes
configured final checkpoints. The [I/O reference](io-reference.md) defines
filenames and configuration; the [boundary formulation](../model/river-boundaries.md)
defines time interpretation and the retained storage policy.
