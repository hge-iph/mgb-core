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
