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

## Final numerical comparison

The reference executables were built at merge checkpoint `afdfc4d` before source changes, using the same compiler and Release options as the refactor. Each executable ran the same staged input and output configuration. `paired-outputs.json` records direct float32 comparisons of every enabled binary, beyond the manifest's tolerance pass/fail result.

- GNU 14.2: all four inertial binaries and all three Muskingum binaries are byte-identical to their same-compiler reference.
- ifx 2026.2: all three Muskingum binaries are byte-identical. Inertial level and flooded area are byte-identical. Of 601,812 values per field, discharge differs at 74 values (maximum 1.52587890625e-5 m3/s); total storage differs at one value (3.0517578125e-5 mm).
- These measurements establish output equivalence at the recorded scope. They do not establish bitwise identity of every internal real64 value or identify the precise optimizer transformation behind Intel's differences.

The fixture resolver verifies release archive and individual-file digests. No expected outputs or tolerances were changed by this refactor. Existing GNU-versus-Intel differences remain distinct from these paired results.

## Runtime measurements

`runtime.json` contains five measured alternating before/after runs after discarding one warmup pair, with the ifx Release executables, identical staged case inputs, output enabled, and noninteractive stdout redirected. Wall time includes initialization and output I/O. The final measurement series ran without another build or regression job in parallel.

| Case | Before median | After median |
| --- | --- | --- |
| Inertial | 3.933 s | 4.042 s (+2.8%) |
| Muskingum | 0.646 s | 0.668 s (+3.4%) |

This small-case result shows modest overhead; it does not support a claim of zero runtime cost or establish large-basin scaling. Arrays retain their layouts and preallocated ownership. HRU and CFL kernels introduce no heap allocations. The active-reservoir list avoids a new full-domain scan at each CFL interval. Compiler flags, routing parallel phases and reduction ordering remain unchanged.

## Scope and remaining numerical contracts

The refactor extracts the existing prescribed reservoir method. Complete reservoir balances and operating rules remain future scientific methods. Reservoir storage is still owned by the existing hydraulic representation; the cap retains its existing mass-balance meaning.

The source's pre-existing first-step reservoir history is undefined before the first output packing, and hotstarts omit both this real32 history and ET resistance carry. The ordinary reservoir reader also prepares a -2 boundary for which another existing geometry expression can index a negative downstream catchment. The coupled contract test uses a valid outlet and explicitly initialized history; it does not validate those separate startup, dam-boundary, or restart issues. Mixed per-catchment routing is not exposed by the current global runtime selection. Pseudo-2D and reservoir-enabled basin regressions remain outside the Magdalena fixtures.

The existing land/floodplain exchange uses different area time levels for soil credit and routing debit. Its conservation correction was not mixed into structural extraction.

Final checks: seven CTest cases pass on Linux x64 with ifx 2026.2 and GNU 14.2; three scientific tests pass with GNU runtime/bounds checks and floating-point traps; 23 architecture tests and 33 regression-harness tests pass; formatting, source-path/link checks, `git diff --check`, and strict MkDocs build pass. Windows ifx and GNU 13.3 require CI validation; supported-platform documentation remains unchanged.
