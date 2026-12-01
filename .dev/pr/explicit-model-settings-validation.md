# Model settings extraction validation

Base: unmodified `main` at `3a20d8246ee9cc7b49e702388e1c282b668b0839`.
Environment: Debian GNU/Linux 13.7 x64, CMake 3.31.6, Intel ifx 2026.2.0
and GNU Fortran 14.2.0. GNU 13.3 and Windows were unavailable.
Fixture archive: `regression-data-v1`, SHA-256
`def82c7c798642014e12de3aec472f079525164be8409dfdb6adfa13c3d41794`.

Both CMake Release builds and both complete CTest suites pass (5/5 per
compiler): architecture, nine targeted settings tests, regression harness,
Magdalena inertial, and Magdalena Muskingum. The fixture inputs, references,
and tolerances are unchanged. Architecture unit tests (16), Fortran format,
strict MkDocs, and `git diff --check` also pass.

Actual branch production outputs were compared byte-for-byte to production
outputs from clean main, built with the same compiler and flags. No source
variants or substituted formulas were used.

| Cases | Comparisons | Result |
| --- | --- | --- |
| Full Magdalena, inertial and Muskingum, both compilers | All seven emitted binaries per compiler; 601,812 samples per file | 14/14 byte-identical |
| Four-step hourly/daily controls, both routing modes and compilers | All 22 emitted binaries per control, with every output flag enabled | 176/176 byte-identical |

The short controls use the existing basin geometry with synthetic 10 mm rain
per step, nonzero vegetation LAI, raw soil WC=0.3, and Kint alternating between
10 and 30 mm/day. They exercise the historical WC ceiling, derived infiltration
below/above its 20 mm/day ceiling, and nonzero timestep-scaled interception.
The new configuration options are omitted in both executables. Each main/branch
pair receives identical inputs. Nondefault options are checked separately by
`model_settings`, including multiplier=1, altered WC/infiltration ceilings,
canopy coefficient and timestep scaling, reference-discharge coefficients,
initial soil fraction and hotstart precedence, ET threshold, invalid settings,
and routing counts 1/7/24/37 with bounds checking.

The compact [byte-equivalence record](explicit-model-settings-byte-parity.json)
contains executable/input/output fingerprints and comparison counts. Detailed
local fingerprints remain in `build/default-parity/{ifx,gfortran}/byte-parity.json`.

```bash
FC=/opt/intel/oneapi/compiler/2026.2/bin/ifx cmake -S . -B build/ifx -DCMAKE_BUILD_TYPE=Release
cmake --build build/ifx -j 4
ctest --test-dir build/ifx --output-on-failure
FC=gfortran cmake -S . -B build/gfortran -DCMAKE_BUILD_TYPE=Release
cmake --build build/gfortran -j 4
ctest --test-dir build/gfortran --output-on-failure
```

The clean-main worktree was built with the same commands. Its existing
regression runner staged the full cases beneath `build/parity/<compiler>/`.
The byte checks used the actual executables and staged inputs:

```bash
python3 tests/model_settings/check_default_parity.py \
  --main-exe ../settings-main-baseline/build/ifx/mgb_model \
  --branch-exe build/ifx/mgb_model \
  --main-results-dir ../settings-main-baseline/build/parity/ifx \
  --results-dir build/default-parity/ifx
python3 tests/model_settings/check_default_parity.py \
  --main-exe ../settings-main-baseline/build/gfortran/mgb_model \
  --branch-exe build/gfortran/mgb_model \
  --main-results-dir ../settings-main-baseline/build/parity/gfortran \
  --results-dir build/default-parity/gfortran
```
