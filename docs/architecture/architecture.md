# Architecture overview

MGB separates simulation coordination, scientific processes, I/O, domain type
definitions, and independent utilities. The application creates the parameter,
forcing, state, exchange, and diagnostic objects. Procedures receive explicit
arguments; type modules contain definitions and allocation routines.

```text
src/
├── simulation/
│   ├── main.f90
│   ├── runner.f90
│   ├── land_step.f90
│   └── river_step.f90
├── types/
│   ├── configuration.f90
│   ├── geometry.f90
│   ├── meteorology.f90
│   ├── land.f90
│   ├── river.f90
│   ├── reservoir.f90
│   └── diagnostics.f90
├── hydrology/
│   ├── radiation.f90
│   ├── interception.f90
│   ├── catchment_routing.f90
│   ├── evapotranspiration/
│   │   ├── evapotranspiration.f90
│   │   └── penman_monteith.f90
│   ├── soil/
│   │   ├── soil.f90
│   │   └── mgb_soil.f90
│   ├── routing/
│   │   ├── routing.f90
│   │   ├── river_muskingum.f90
│   │   └── river_inertial.f90
│   └── reservoirs/
│       ├── reservoirs.f90
│       ├── prescribed_release.f90
│       └── water_balance.f90
├── io/           configuration, static inputs, meteorology, reservoirs,
│                 hotstarts, outputs, log, and file-unit constants
└── common/       dates, interpolation, and runtime utilities
```

## Dependency direction

```text
main → runner → land_step → radiation, interception, ET, soil, catchment routing
             → river_step → routing, reservoirs
             → I/O

process facade → methods within that process
simulation, hydrology, I/O → domain types and common utilities
```

Cross-process calls belong to the simulation coordinators. The ET, soil,
routing, and reservoir facades own their method imports. New methods share
physical input/output meanings and can introduce their own coefficients and
state within their process. New physical processes receive an explicit
connection in the appropriate coordinator.

`types/` is the sole data-definition layer. State has one owner, and array
kinds and dimensions retain their established numerical meaning. Forcing is
separate from derived land/river exchanges. Scientific history is separate
from serialization buffers.

## Architecture references

- [Components and dependencies](components-and-dependencies.md) defines domain
  ownership, process interfaces, extension points, and policy enforcement.
- [Execution and data flow](execution-and-data-flow.md) describes the lifecycle
  and current-step and previous-step dependencies.
- [I/O reference](io-reference.md) defines runtime files, namelists, and records.
- [Legacy migration reference](../migration/overview.md) maps historical names
  to current source and data owners.
- [Design decisions](design-decisions.md) records scientific and build constraints.
