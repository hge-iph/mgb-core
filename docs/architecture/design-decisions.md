# Design decisions

## Domain ownership and explicit dependencies

`src/common/types` defines cohesive geometry, parameter, forcing, state, exchange,
and diagnostic types. The application creates their instances. Scientific
procedures receive the data relevant to their responsibility. The code has
one data-definition layer and one owner for each stored value.

Array kinds, shapes, allocation extents, and traversal order retain their
established numerical meaning. Derived types group existing array descriptors;
process calls pass them by reference. Small scalar results support pure
calculations and candidate solutions without allocating in HRU/substep loops.

## Scientific processes and numerical coordination

Named processes have stable interfaces and named scientific methods. The
current soil method retains its combined iterative balance because accepted
fluxes and next storage are numerically coupled. Radiation and interception
use pure functions; routing uses explicit in-place array updates.

`land_step` and `river_step` coordinate process interactions. Canopy demand
and throughfall feed the current soil evaluation. Muskingum retains reach
ordering and prior/current boundary interpolation; inertial routing retains
CFL substeps and discharge/continuity phases. These schedules express the
actual numerical methods instead of imposing one universal integration loop.

The routing facade exposes network advancement, hydraulic substep capability,
timestep selection, discharge advancement and continuity advancement. Concrete
method procedures remain private to the facade's imports. The river coordinator
evaluates general boundary series between those phases. The land coordinator
receives read-only routing flags, routing methods and flooded areas;
hydraulic work arrays remain with river routing. The physical outer step
receives geometry and atmospheric forcing with `intent(in)`.

General prescribed discharge replaces the natural outgoing flow. Inertial
continuity retains zero clipping and the legacy release bankfull cap.
The universal input interface owns series interpretation; it introduces no
reservoir geometry or operating-rule model. Wind contributes to the inertial
momentum equation.

### Calculation versus integration

```mermaid
flowchart TD
    Q{"What does the calculation require?"}
    Q -->|"Scalar values, no external effects"| P["Pure calculation<br/>radiation and interception"]
    Q -->|"Joint balance correction"| S["Accepted solution<br/>soil storage + compatible fluxes"]
    Q -->|"Large arrays and staged network updates"| R["Explicit in-place procedures<br/>routing discharge and continuity"]
    P --> C["Coordinator commits returned state<br/>and connects physical exchanges"]
    S --> C
    R --> T["Coordinator preserves phase order<br/>and numerical synchronization"]
```

Pure functions express calculations that support that contract. The soil
method returns its dry-fallback status and the land coordinator reports the warning; facade dispatch
can terminate for unsupported methods. Purity is therefore a property of
specific calculations rather than a requirement imposed on every process.
An accepted next storage is useful when integration and flux limiting are
inseparable; a standalone flux is useful when a later integration can consume
it without repeating or contradicting those constraints.

## Runtime contracts and I/O

I/O modules own configuration, input, output, hotstart, and log files.
Namelist adapters preserve published bare keys. Input filenames, record
order, numeric precision, direct-access record lengths, and hotstart payloads
retain their established contracts. Method selectors default to the existing
scientific formulations.

Scientific history and diagnostics have separate owners. Raw atmospheric
precipitation is immutable to scientific consumers; derived throughfall is a
land/river exchange. Previous real32 discharge is river history even when it
has the same value as a serialized output record.

Land, river and shared ET diagnostics retain the original real32 assignment
rounding after each HRU and hydraulic substep. The runner owns opaque
`output_buffers` records defined by `output_io`; their components are private.
Packing copies completed diagnostics and physical state into those records.
Scientific methods operate independently of serialization buffers.

## Visibility and dependency checks

Project imports use `only` lists. All modules have default-private visibility
and an explicit public API. Process implementations use helpers within their
process, domain types, and common utilities. Cross-process calls occur in the
simulation coordinators. The checker rejects circular module dependencies,
module-level mutable instances, and explicit saved mutable state.

## Build and numerical evidence

CMake builds a reusable object target and the `mgb_model` executable. Both
receive their compiler settings; the final executable retains OpenMP and Intel
MKL/IPO link options. Scientific contract tests link the same objects used by
the application. Supported environments remain those documented in the
[build guide](../development/build.md).

```mermaid
flowchart LR
    SRC["Fortran sources<br/>excluding main"] --> CORE["mgb_core OBJECT target"]
    CORE --> APP["mgb_model + main"]
    CORE --> TEST["Four scientific contract executables"]
    APP --> REG["Magdalena inertial<br/>and Muskingum regressions"]
    POLICY["Python architecture checker<br/>and harness tests"] --> CTEST["CTest validation"]
    TEST --> CTEST
    REG --> CTEST
```

The core target shares compiled implementation objects between the application
and scientific tests. It is a build boundary, rather than a new runtime layer
or a published library API.

The Magdalena cases cover both routing paths. Focused tests cover accepted
soil/canopy balances, ET memory isolation, and prescribed river boundaries.
Paired executable comparisons distinguish structural changes from existing
cross-compiler differences. The cases leave complete reservoir operation,
pseudo-2D behavior, and complete restart equivalence outside their coverage.

### Performance boundaries

| Choice | Implication |
| --- | --- |
| Allocatable arrays remain separate components | Whole-owner arguments pass existing storage through the call boundary; process calls do not request copies of basin arrays |
| Scalar HRU input/result records | Small local values make dependencies inspectable without heap allocation in HRU loops |
| In-place hydraulic arrays | Discharge/continuity avoid allocating whole-network candidate states per substep |
| Sparse wind direction references | Direction files load only for active stress parameters |
| Ordered land traversal and hydraulic barriers | Existing numerical dependencies constrain safe parallelism and scheduling changes |

Compilers can create temporaries for array expressions or noncontiguous
sections, so explicit types alone do not guarantee allocation-free execution.
The current kernels retain existing array layouts and avoid new per-HRU or
per-CFL heap allocations. Runtime dispatch and additional procedure boundaries
still require measurement. The refactor validation measured an approximately
3% runtime increase on its Magdalena runs; those measurements do not establish large-basin scalability.
The [testing guide](../development/testing.md) describes numerical comparison
and performance tooling.

## General prescriptions and wind

The river coordinator evaluates the shared boundary series at hydraulic
substeps and supplies the optional wind momentum term. Discharge prescriptions
override the natural outlet flow. Inertial continuity retains zero clipping
and the prescribed-release bankfull cap. MC retains the upstream recurrence
and component bookkeeping. These legacy corrections can alter water storage.
The [boundary formulation](../model/river-boundaries.md) defines the retained
time-series treatment and diagnostics. Additional connection solvers and exact
MC companion restarts are outside this branch.
