# Modularity refactor validation

Environment: Linux x64; Intel ifx 2026.2.0; GNU Fortran 14.2.0; CMake Release with OpenMP. GNU 14.2 is an additional local check, not a newly declared supported baseline. Windows and GNU 13.3 require CI validation.

The branch merges main's regression update (`2764fb8`) before source changes.
Both Magdalena tests pass on the unchanged Intel executable, with zero difference from the refreshed reference outputs.

## Owned data checkpoint

The application owns geometry, parameters, state, forcing, exchanges and output objects. `src/vars` is removed. Namelist names and binary record layouts are preserved. ET resistance carry becomes explicit run-owned memory. Meteorology stays separate from land-exported precipitation; prior outer-step real32 discharge is scientific river history.

Both Magdalena regressions pass with ifx and GNU 14.2. Architecture and formatting checks pass; 16 architecture and 33 regression-tool tests pass. Initial paired ifx comparisons show byte-identical Muskingum binaries and small inertial differences (maximum discharge difference 3.0518e-5 m3/s; total storage 1.5259e-5 mm), with level and flooded area byte-identical. Further scientific extraction and final equivalence checks follow in subsequent checkpoints.

## Land process checkpoint

`land_step` coordinates pure radiation and interception calculations, ET demand and explicit resistance memory, the combined MGB soil solution, and terrestrial routing. ET and soil facades select the current named methods through optional integer namelist selectors (both default to 1). Accepted soil fluxes accompany next storage; the existing deficit-correction order stays within the MGB method.

`process_contracts` checks wet/dry/saturated/subdaily soil balances and bounds, canopy balance and energy sharing, and independent ET memory instances. All five CTest cases pass with ifx and GNU 14.2. The reusable object target retains compiler options and final-executable OpenMP/MKL/IPO link settings.

## River coupling checkpoint

`river_step` owns the inertial CFL schedule and keeps Muskingum's previous/current lateral history ordering. The routing facade owns preparation, initialization and method imports. Reservoir facades compute prescribed-release boundaries and bankfull-volume constraints, which routing consumes as data at the existing numerical points.

Reservoir preparation builds a list of active mapped catchments using the hydraulic subbasin limits. Disabled reservoirs add no full-domain scan to CFL intervals; inactive catchments do not read forcing or history. Boundary tests cover missing/zero targets and activation timing. A synthetic single-outlet coupled test uses defined prior discharge and checks same-step release, current lateral flow, the volume cap, and stage interpolation across multiple CFL substeps.

All seven CTest cases pass with ifx and GNU 14.2. The three scientific contract executables also pass GNU bounds/runtime checks with invalid/zero/overflow floating-point traps. Architecture tooling has 23 passing tests, including new method/process discovery, cross-process imports, mutable module storage, explicit/implicit saved locals and circular imports.
