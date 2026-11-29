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
