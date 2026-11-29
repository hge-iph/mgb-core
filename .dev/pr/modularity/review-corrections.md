# Adversarial review corrections

The starting checkpoint is `addf9b2`. Corrections retain numerical kinds,
array layouts, traversal order, hydraulic phases, and binary formats.

## Build module discovery

The core target exports the configuration-specific module directory for
Visual Studio with Intel Fortran. Other generators retain the existing path.
CMake documents this Visual Studio suffix in `Fortran_MODULE_DIRECTORY`.

Local environment: Debian 13.7 x64, CMake 3.31.6, Intel ifx 2026.2.0, and GNU
Fortran 14.2.0. GNU 14.2 remains an additional local check; the supported GNU
baseline remains 13.3. The commands for each compiler are:

```bash
FC=gfortran cmake -S . -B build/gfortran -DCMAKE_BUILD_TYPE=Release
cmake --build build/gfortran -j 4
ctest --test-dir build/gfortran --output-on-failure
PATH=/opt/intel/oneapi/compiler/latest/bin:$PATH FC=ifx cmake -S . -B build/ifx -DCMAKE_BUILD_TYPE=Release
cmake --build build/ifx -j 4
ctest --test-dir build/ifx --output-on-failure
```

Windows Visual Studio Release/Debug builds remain unavailable locally. The
generator-specific correction requires validation on that supported platform.

Both Linux compiler builds and all seven CTest cases passed at the build-path
checkpoint, including both Magdalena cases.

## Policy checkpoints

Explicit process ownership separates radiation and ET within `surface_energy`.
Unregistered hydrology modules receive an ownership diagnostic. The ownership
checkpoint passed 27 architecture tests and a strict MkDocs build.

Storage checks track type definitions and interfaces, accept component defaults,
and reject initialized derived/pointer locals, `SAVE`, and `DATA`. Shared lexical
helpers preserve quoted comments and semicolons. The storage checkpoint passed
31 architecture tests, 33 regression-harness tests, and source formatting.

The formatting checkpoint covers both `src` and `tests/science` by default,
using one project-procedure catalogue. All 32 policy tests and the scientific
contracts passed on both compilers.

## Diagnostic ownership checkpoint

Land, river and ET diagnostic types own the existing real32 accumulators.
The shared ET total retains every per-HRU and per-substep rounded update.
Output I/O owns private serialization fields; the runner allocates its records
once. Scientific APIs receive physical diagnostics rather than file records.

Both compiler builds and all eight CTest cases pass. The new independence
contract checks finite physical trajectories and diagnostic accumulation over
three outer steps with two active HRUs and multiple hydraulic intervals,
comparing repeated packing against a case without packing.

`diagnostics-paired-outputs.json` compares saved `addf9b2` executables with this
checkpoint using each compiler's same Release settings. The verified Magdalena
inputs and routing configurations were staged as usual, with additional land
ET, soil, linear-storage, runoff and potential-ET products enabled. All 19
inertial and 18 Muskingum binaries are byte-identical on both compilers. Each
field has 601,812 finite real32 values. Expected fixtures and tolerances remain
unchanged. The three formerly allocated record fields for incremental flow,
groundwater flow and capillary water had no serialization call sites; their
scientific diagnostics remain available.

## Routing interface checkpoint

The facade owns concrete method selection and exports network advancement,
hydraulic substep capability, timestep selection, discharge and continuity.
Reservoir coupling remains between the same phases. Land receives read-only
routing flags, substitution masks and flooded-area arrays; its interface
excludes full hydraulic state and parameter objects. Geometry and forcing
arguments at the physical outer step are read-only. Meteorological input uses
read-only geometry as well.

Both Release compiler builds and all eight CTest cases pass. The additional
GNU Debug build uses `-fcheck=all -ffpe-trap=invalid,zero,overflow -fbacktrace`;
all four scientific contracts pass. `routing-paired-outputs.json` records
byte-identical agreement with the original executables for all 19 inertial and
18 Muskingum products on both compilers. Formatting and strict MkDocs pass.
Diagnostic arrays and output records are allocated before the timestep loop;
packing adds copies of completed diagnostic arrays once per outer step.

The Debug validation commands were:

```bash
FC=gfortran cmake -S . -B build/gfortran-check -DCMAKE_BUILD_TYPE=Debug \
  '-DCMAKE_Fortran_FLAGS=-fcheck=all -ffpe-trap=invalid,zero,overflow -fbacktrace'
cmake --build build/gfortran-check -j 4
ctest --test-dir build/gfortran-check --output-on-failure -R contracts
```

## Final policy review

Assignments to an array named `data` remain ordinary executable statements;
actual `DATA` initialization still requires explicit owned storage. Quoted
parentheses in declaration selectors preserve attribute parsing. All 34 policy
tests and the source/scientific-test formatting check pass at this checkpoint.
