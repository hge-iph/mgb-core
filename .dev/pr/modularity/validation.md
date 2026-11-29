# Modularity refactor validation

Environment: Linux x64; Intel ifx 2026.2.0; GNU Fortran 14.2.0; CMake Release with OpenMP. GNU 14.2 is an additional local check, not a newly declared supported baseline. Windows and GNU 13.3 require CI validation.

The branch merges main's regression update (`2764fb8`) before source changes.
Both Magdalena tests pass on the unchanged Intel executable, with zero difference from the refreshed reference outputs.

## Owned data checkpoint

The application owns geometry, parameters, state, forcing, exchanges and output objects. `src/vars` is removed. Namelist names and binary record layouts are preserved. ET resistance carry becomes explicit run-owned memory. Meteorology stays separate from land-exported precipitation; prior outer-step real32 discharge is scientific river history.

Both Magdalena regressions pass with ifx and GNU 14.2. Architecture and formatting checks pass; 16 architecture and 33 regression-tool tests pass. Initial paired ifx comparisons show byte-identical Muskingum binaries and small inertial differences (maximum discharge difference 3.0518e-5 m3/s; total storage 1.5259e-5 mm), with level and flooded area byte-identical. Further scientific extraction and final equivalence checks follow in subsequent checkpoints.
