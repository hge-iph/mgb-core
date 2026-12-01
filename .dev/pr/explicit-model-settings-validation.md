# Model settings and absolute inputs: validation

Base: unmodified `main` at `3a20d8246ee9cc7b49e702388e1c282b668b0839`.
Environment: Debian GNU/Linux 13.7 x64, CMake 3.31.6, Intel ifx 2026.2.0
and GNU Fortran 14.2.0. GNU 13.3 and Windows were unavailable locally.
Fixture archive: `regression-data-v1`, SHA-256
`def82c7c798642014e12de3aec472f079525164be8409dfdb6adfa13c3d41794`.

Both Release builds and full CTest suites pass (5/5 per compiler): architecture,
12 compiled settings tests (including actual reader bit-pattern checks),
regression harness, Magdalena inertial, and Magdalena Muskingum. Eight pure
Python migration/harness tests cover field precision, one-time execution,
fingerprints, staging order, headers/line endings, and visible failure on
unrepresentable fields.
Architecture unit tests (16), Fortran format, strict MkDocs, and diff checks
also pass. Archive digests, expected arrays, and tolerances are unchanged.

Main uses original raw parameters. The branch uses explicitly prepared
absolute parameters: resistance ×1.5; WC=min(WC,float32(0.1)); and
Kinf=min(Kint,20). Both manifests declare `effective-parameters-v1`; the
shared offline helper records the transformations and source/prepared hashes.
The raw and prepared input bytes intentionally differ in the two parameter
files and the added migration record. Other input bytes remain unchanged.
No runtime transform, compatibility option, or source variant is used.

| Production comparisons against actual main | Files checked | Result |
| --- | --- | --- |
| Full Magdalena, both routing modes and compilers | Seven emitted binaries per compiler, 601,812 samples per file | 14/14 byte-identical |
| Four-step hourly/daily controls, both routing modes and compilers | All 22 emitted binaries per control | 176/176 byte-identical |

Short raw controls use 10 mm rain per step, nonzero LAI, WC=0.3, and Kint
alternating 10/30 mm/day. Main consumes these raw inputs; the branch consumes
separately migrated copies (WC=float32(0.1), Kinf=10/20). Canopy timestep
scaling remains active. Nondefault settings and direct supplied resistance,
WC above 0.1, Kinf=0/7/50, and the state drainage timescale are checked
separately by the compiled settings suite.

The soil limiter retains the historical compiler evaluation of constant
`w/10.0`: Intel uses a stored real64 reciprocal computed once from the
configured timescale; GNU uses division by that timescale. A compile-time
guard in this source alone preserves each compiler's rounding. There is no
runtime mode, default-value branch, or compiler-wide floating-point change.

[Compact fingerprints](explicit-model-settings-byte-parity.json) record both
source/prepared trees, the migration, output digests, and comparison counts.
Detailed records are in `build/absolute-input-parity/{ifx,gfortran}/byte-parity.json`.

```bash
FC=/opt/intel/oneapi/compiler/2026.2/bin/ifx cmake -S . -B build/ifx -DCMAKE_BUILD_TYPE=Release
cmake --build build/ifx -j 4
ctest --test-dir build/ifx --output-on-failure
FC=gfortran cmake -S . -B build/gfortran -DCMAKE_BUILD_TYPE=Release
cmake --build build/gfortran -j 4
ctest --test-dir build/gfortran --output-on-failure
```

The clean-main worktree was built with the same compiler and optimization
flags. Its original regression runner staged raw full cases beneath
`build/parity/<compiler>/`. Byte checks used the actual production executables:

```bash
python3 tests/model_settings/check_default_parity.py \
  --main-exe ../settings-main-baseline/build/ifx/mgb_model \
  --branch-exe build/ifx/mgb_model \
  --main-results-dir ../settings-main-baseline/build/parity/ifx \
  --results-dir build/absolute-input-parity/ifx
python3 tests/model_settings/check_default_parity.py \
  --main-exe ../settings-main-baseline/build/gfortran/mgb_model \
  --branch-exe build/gfortran/mgb_model \
  --main-results-dir ../settings-main-baseline/build/parity/gfortran \
  --results-dir build/absolute-input-parity/gfortran
```
