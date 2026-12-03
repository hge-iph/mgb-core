# Hydrology refactor validation

The comparison used Ubuntu 26.04.1 LTS x86-64, CMake 4.2.3, Ninja, OpenMP
and Release optimization. The compilers were GNU Fortran 13.3.0 and Intel
ifx 2026.2.0. Windows validation remains pending.

```bash
FC=gfortran cmake -S . -B build/gfortran -G Ninja -DCMAKE_BUILD_TYPE=Release
FC=ifx cmake -S . -B build/ifx -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_EXE_LINKER_FLAGS="$LDFLAGS -Wl,--no-as-needed"
for compiler in gfortran ifx; do
    cmake --build "build/$compiler"
    ctest --test-dir "build/$compiler" --output-on-failure
done
```

The Intel linker option overrides the local Pixi environment's
`--as-needed` flag for the test executables.

## Released reference

Each compiler passed eight of nine CTest tests, including all process contracts
and the Magdalena Muskingum regression. The Magdalena inertial regression
exceeded the v2 tolerances for discharge, level, total water storage and
flooded area. The same failure occurs with the settings base (`9bedc33`)
and the modularity branch before this change (`b445940`). Both include the
junction-width correction (`343ccbf`), which postdates the v2 reference
source (`771bc41`).

## Paired same-compiler runs

All three revisions used the same verified Magdalena v2 inputs. Each output
product contains 601,812 float32 values (458 catchments × 1,314 steps).

| Compiler and case | Compared with settings base | Compared with prior modularity branch |
| --- | --- | --- |
| GNU, both cases | All seven binary products identical | All seven binary products identical |
| Intel, Muskingum | All three binary products identical | All three binary products identical |
| Intel, inertial | 88 discharge values differed, maximum absolute difference 0.00001526 m³/s | 96 discharge values differed, maximum absolute difference 0.00006104 m³/s |

The three other Intel inertial products matched both revisions byte for byte.
To reproduce the comparisons, build each revision in its own checkout. For
each checkout and compiler, preserve each case's outputs in a separate
results directory. For example, from the checkout under test:

```bash
python tests/regression/run_regression.py \
    --case-dir tests/regression/magdalena_inertial \
    --exe build/ifx/mgb_model --results-dir /tmp/mgb-current-ifx-inertial
```

The regression runner retains the output files when a reference comparison
fails. Compare the corresponding `output/*.bin` files across checkouts.

## Diff review against the settings PR

`attributes`, `forcing` and `parameters` retain their contents under
`common/vars`. `config` adds the three method selectors. `state` adds
throughfall, ET resistance carry and rounded previous outer discharge. The
Muskingum-Cunge source retains its contents in the river directory.

The catchment file is split into the HRU coordinator, process entry points
and equation procedures. The runner collects routing lifecycle calls and catchment–river coupling. Reservoir release and volume limiting remain inside inertial substeps.
The interpolation helper is private to inertial routing. The unused runtime
support module is removed.

The configuration reader adds selector keys and rejects unsupported values.
Output I/O gains record packing, while hydrology owns the discharge history.
Catchment and reservoir readers expose file data to scientific preparation.
The remaining I/O files, `main.f90` and `date_time.f90` match the settings
base. CMake shares compiled model objects between the executable and focused
tests. The architecture checker records the process call graph and permits
shared storage in the five variable modules.

The documentation review checked source paths, migration routine names,
shared-variable identifiers, workflow triggers, the nine-test inventory,
scientific handoffs and serialization. Formatting, all 31 architecture and
format-tool unit tests, the strict MkDocs site, the downloadable preview build
and whitespace checks passed. Historical regression-release preparation
records from the settings base are retained.


## Runner and input-preparation follow-up

The same environment and build commands above validate the follow-up to
`a618a8f`. All seven basin output products match `a618a8f` byte for byte
with GNU Fortran and Intel ifx. Both complete CTest suites pass eight of nine
tests, with the inherited Magdalena inertial reference failure.

The runner owns catchment–river sequencing and rounded discharge history.
The former standalone coupling and channel-routing wrappers are removed.
The catchment sequence lives in `catchment/catchment.f90`, with module
`catchment`.

The static reader returns raw catchment IDs and geometry. The runner derives
reference discharge, outlets and length floors, redistributes open-water
HRUs, then validates WC for active soil HRUs. Slope unit conversion remains
part of decoding the input representation.

Reservoir I/O returns flags and per-reservoir catchment lists in temporary
arrays. It validates record dimensions and catchment indices before those
records reach preparation. The runner selects outflow loading. Reservoir
preparation applies dam mapping, upstream-link termination, constant-area
lake volume tables and series activation. Observation date alignment stays
with the outflow reader. Integer elevation conversion and single-precision
volume increments retain the existing lake-table calculation.

Focused tests use the production runner entry points to check raw HRU
fractions, length floors, redistribution and active-soil validation. The
reservoir contract reads synthetic configuration and dated outflows through
the runner, covering dam mapping, upstream termination, lake volumes, legacy
rounding, missing and zero observations, empty catchment lists and independent
simulation/lake flags. Disabled reservoirs complete preparation with the
outflow file absent. The four scientific contracts still link the production
model objects.


## Extension documentation and drift audit

The extension guide describes the current mutating process APIs, state
indices, kinds, units, selector validation, dispatch and source registration.
It includes a worked second-soil-method dispatch, additional-store/restart
decisions, snow insertion points and river/reservoir timing. Architecture
references record writers, lifetimes, the production call sequence and
cross-domain exchanges.

The source review distinguished reservoir simulation and lake flags,
strictly positive cap activation from nonnegative release targets, and
whole-day initial series alignment from subsequent row reading. It qualified
capillary-credit versus clamped groundwater debit and the effect of adding
melt to the hydraulic throughfall exchange. It corrected the regression
product inventory, configurable ET threshold and radiation-input description.
The checker documentation describes module imports rather than claiming to
verify numerical call execution.

Validation covers both strict MkDocs builds, internal documentation links,
referenced source paths, mapped routine names, shared-variable mappings and
the three-column table limit. Scientific source files are unchanged in this
documentation revision.
