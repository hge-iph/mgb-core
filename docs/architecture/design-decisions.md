# Design decisions

## Domain ownership and explicit dependencies

`src/types` defines cohesive geometry, parameter, forcing, state, exchange,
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

Reservoirs form a separate process. The present prescribed-release method
retains hydraulic storage and its existing cap. Complete reservoir balances
and operating rules can extend this boundary with owned operation state and
shared accepted transfer volumes.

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

The Magdalena cases cover both routing paths. Focused tests cover accepted
soil/canopy balances, ET memory isolation, and prescribed reservoir boundaries.
Paired executable comparisons distinguish structural changes from existing
cross-compiler differences. The cases leave reservoir-enabled basin runs,
pseudo-2D behavior, and complete restart equivalence outside their coverage.
