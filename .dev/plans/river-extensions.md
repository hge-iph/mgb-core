# General river prescriptions and wind

The subsequent [RS downstream comparison](../pr/rs-downstream-comparison.md) records the restoration of lateral connections and the current outlet and assimilation roles.

## Alignment with revised modularity

The upstream merge adopts the five flat variable modules, the runner's input
preparation and catchment–river sequencing, and method-owned routing schedules.
General boundaries, independent series, sparse wind and interval diagnostics
retain the behavior of `999537c`. Extension data uses parallel arrays and
packed series ranges rather than domain-state bundles.

## Scope after scientific rollback

The branch retains universal boundary definitions, shared timestamped series,
constant/instantaneous/interval-mean discharge, inertial external stage,
sparse wind parameters and inertial wind stress. The junction-width fix is
inherited from the base stack.

The 2026-12-02 rollback restores upstream MC coefficients, recurrence,
component bookkeeping, timestep precision and binary restart behavior.
General prescriptions replace the catchment outlet and contribute additively
to downstream input; their segment means preserve the prescribed volume.
Dry prescribed flows use finite component fractions and zero velocity.

Inertial routing accepts the prescribed discharge without water-availability
scaling. Continuity clips negative storage to zero and caps storage at
bankfull for every discharge-controlled catchment, including signed
prescriptions. External stage remains a momentum boundary. Rating-curve
storage resets and reservoir geometry/operation rules remain excluded.

The added lateral-connection solver, shared donor limiter, MC conservative
storage reconciliation, mandatory MC/connection restart companions and manual
RS test driver are removed. Disposable RS comparisons live in `runs/`.

## Validation

CTest registrations remain the eight inherited upstream tests, with the
retired reservoir suite removed. Architecture enforcement and regression
checks define test development scope. The coupling regression checks the
restored release cap. Magdalena references and tolerances remain unchanged.
The separate junction-width fix requires inertial reference updates after
merge; the MC rollback uses the existing upstream reference.

The repeated long comparison uses the same 37-day staged forcing, seven warm-up
days and 30 evaluation days, four core threads, matched RS initial/outlet
adapters, and four wind/prescription combinations. Scripts, source copies,
results and interactive reports belong in `runs/prescription-rollback/`.

## Rollback checks on Linux

The Release builds complete with GNU Fortran 14.2.0 and Intel ifx 2026.2.0.
GNU 14.2 is the available investigation compiler; the documented GNU baseline
remains 13.3. Both compiler suites pass seven of eight registered tests.
The remaining inertial fixture failure has the junction-width signature:
GNU has 230805 Q, 1886 stage, 157799 TWS and 53684 area values outside v2
tolerances; Intel differs by one Q value. MC passes, with GNU Q maximum
absolute difference 0.001953125 m3/s and exact runoff and terrestrial TWS.
Existing references and tolerances remain unchanged.

The standalone disposable MC check in `runs/prescription-rollback/` verifies
mandatory release from a dry donor, zero release, interval means and additive
tributaries. MkDocs strict build and the architecture checker pass.
