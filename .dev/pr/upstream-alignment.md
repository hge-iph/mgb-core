# River extensions aligned with revised modularity

The merge incorporates `refactor/modularity` at `9a10e0b` into the feature tip
`999537c`. Both existing local commits and published feature history remain
parents of the integration. Remote branches remain unchanged.

## Resulting structure and behavior

The five flat variable modules own model storage. The runner prepares raw
catchment inputs and coordinates catchment and river calculations. Each river
method owns its integration schedule. The former typed-state modules,
initialization/step wrappers and routing facade are removed.

Boundary definitions use parallel arrays in `forcing`. Independent boundary and
wind-direction series use packed timestamp/value arrays with offsets and
counts. Wind parameters live in `parameters`; evaluated boundary values and
interval volume diagnostics live in `state`. The shared series equations take
explicit arrays. No additional shared-state namespace or derived-type storage
layer is introduced.

The current feature tip remains the scientific baseline. Prescriptions, external
stage, wind timing and signs, exact discharge enforcement, storage clipping and
caps, additive MC tributaries, output packing and binary restarts retain their
behavior. Allocation keeps the reserved lateral-flow restart slot zeroed, as
in the feature baseline. The catchment sequence keeps land calculations active at prescribed
and legacy substitution sites. The retired reservoir process, lateral solver,
donor limiter and restart companions remain removed.

The architecture checker permits the named river-helper dependencies and the
two forcing readers' access to `series_io`. Three new architecture unit tests
cover those permissions and their limits. CTest retains its eight inherited
registrations. The existing model-settings test checks retired reservoir keys
against the migration error rather than an active reservoir selector.

## Environment and commands

Validation used Ubuntu 26.04.1 LTS x86-64, CMake 4.2.3, Ninja, OpenMP, Release,
GNU Fortran 13.3.0 (conda-forge) and Intel ifx 2026.2.0. Windows validation is
pending. The local workspace environment requires its compiler tools on PATH
and its runtime libraries on LD_LIBRARY_PATH:

```bash
export PATH="/run/media/rb/DATA/projs/.workspace/bin:/run/media/rb/DATA/projs/.pixi/envs/default/bin:$PATH"
export LD_LIBRARY_PATH="/run/media/rb/DATA/projs/.pixi/envs/default/lib:${LD_LIBRARY_PATH:-}"
FC=gfortran cmake -S . -B build/gfortran -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_EXE_LINKER_FLAGS="-Wl,--no-as-needed -latomic"
FC=ifx cmake -S . -B build/ifx -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_EXE_LINKER_FLAGS="-Wl,--no-as-needed -latomic"
cmake --build build/gfortran --parallel 4
cmake --build build/ifx --parallel 4
ctest --test-dir build/gfortran --verbose --output-on-failure
ctest --test-dir build/ifx --verbose --output-on-failure
python -m unittest discover -s tests/architecture
python scripts/check_fortran_format.py
python scripts/check_fortran_architecture.py
python -m mkdocs build --strict
git diff --check
```

The linker override addresses this environment's MKL dependency on libatomic
and its linker retention settings. Project compiler flags remain unchanged.

## Regression evidence

Each compiler passes seven of eight CTests, including Magdalena Muskingum.
The remaining inertial v2 reference failure occurs before and after the merge.
GNU has 230805 discharge, 1886 level, 157799 total-storage and 53684 flooded-area
values outside the pinned tolerances. Intel has 230804 discharge values outside
tolerance and the same other counts. The inherited junction-width correction
postdates that reference. Fixture pins, reference files and tolerances remain
unchanged.

Paired runs use the verified v2 inputs, four OpenMP threads and all 601812
float32 values in each product:

| Compiler | Paired comparison with `999537c` |
| --- | --- |
| GNU 13.3 | All seven output products are byte-identical. |
| Intel ifx | Six products are byte-identical. Inertial discharge differs at 95 values, maximum absolute difference 0.00006103515625 m³/s. |

The Intel difference is limited to discharge rounding at the same scale recorded
by upstream's modularity comparison. All physical storage, stage, area and
terrestrial output products match. All 34 architecture/format unit tests,
source policies, whitespace checks and the strict documentation build pass.

## Disposable feature checks

`runs/upstream-alignment/` holds the source snapshots, scripts, logs and results.
Nine three-day scenarios run before and after the merge with both compilers:
zero and constant MC discharge, interval-mean and instantaneous MC series with
seven substeps, signed inertial discharge, external stage, zero and active wind,
and combined wind and discharge. The wind cases include independent direction
grids. All 32 compared binary products per compiler match byte for byte.
Boundary volumes match exactly with GNU; Intel's maximum absolute volume
difference is 0.00000017881393432617188 m³.

Both implementations read the pre-merge legacy binary restart payloads in all
18 scenarios, retain matching payload sizes and produce matching resumed
outputs within 0.0001 absolute plus 1e-7 relative tolerance. These checks assess
compatibility with the previous implementation, rather than complete restart
state equivalence.

Twelve rejection checks cover unsupported MC stage and negative flow, duplicate
identifiers, repetition tokens, insufficient closing coverage and MC wind.
Disposable production-object checks verify mandatory release from dry storage
and zero clipping with both compilers. Zero-coefficient wind produces output
identical to disabled wind with each compiler. No feature suite is registered.
