# Regression fixture release validation

> Historical upstream release record: [original revision](https://github.com/hge-iph/mgb-core/blob/23f1a395d2c2c97baab744d8af814a53dedfdffe/.dev/pr/validation.md). Current river-extension behavior and validation are recorded in [river-extensions-review.md](river-extensions-review.md).

The baseline source is `51e3813a7a9dc417ecb96ead0948670abe5c7445` (PR #22).
The published fixture set is [regression-data-v1](https://github.com/hge-iph/mgb-core/releases/tag/regression-data-v1).
Archive SHA-256: `def82c7c798642014e12de3aec472f079525164be8409dfdb6adfa13c3d41794`.

## Baseline evidence

Both models build on Debian GNU/Linux 13 x64 with CMake 3.31.6. Original
references fail inertial discharge on four values with both compilers;
Muskingum passes. `baseline-drift.json` records the seven comparisons of the
original references against new Intel outputs, including finite-value/shape
validation, p99, maximum errors, locations, and tolerance counts. The refreshed
references record PR #22's precision change with existing inputs, configurations,
coverage, and tolerances. Non-compared legacy expected products retain their
previous bytes, as listed in the release metadata.

## Local checks

- Intel `ifx` 2026.2.0: Release build; all four CTest entries pass using a verified
  archive cache, followed by a fresh published download and cache reuse.
- GNU Fortran 14.2.0: Release build; all four CTest entries pass using offline
  fixtures. GNU 14 is additional evidence and retains unvalidated compiler status.
- All 33 regression-harness unit tests and 16 architecture unit tests pass.
- The architecture checker and strict MkDocs build pass; `git diff --check` is clean.
- Draft release download matched the archive SHA-256 and all 35 file digests.
- Publication and a fresh anonymous download passed before deleting fixture data.
- GNU Fortran 14.2 also passes all four CTest entries after fixture removal,
  using a separate cold public download cache.
- A clean clone of commit `9d16d6a` builds with GNU 14.2 and passes all four CTest
  entries through another cold public download. Its working tree remains clean.
- Repacking the fixture archive produces identical bytes. Every archived input
  and preserved legacy expected product matches its original source bytes.
- Windows validation is unavailable in this environment.

## Commands

```bash
source /opt/intel/oneapi/setvars.sh --force
FC=ifx cmake -S . -B build/ifx -DCMAKE_BUILD_TYPE=Release
cmake --build build/ifx --parallel 4
python3 .dev/pr/prepare-regression-release.py build/ifx/mgb_model
python3 -m unittest discover -s tests/regression
python3 tests/regression/resolve_fixtures.py --cache-dir build/fixture-release/public-cache
cmake -S . -B build/ifx -DMGB_REGRESSION_FIXTURES_DIR= -DMGB_REGRESSION_CACHE_DIR="$PWD/build/fixture-release/public-cache"
ctest --test-dir build/ifx --verbose --output-on-failure
FC=gfortran cmake -S . -B build/gfortran -DCMAKE_BUILD_TYPE=Release -DMGB_REGRESSION_FIXTURES_DIR="$PWD/build/fixture-release/fixtures"
cmake --build build/gfortran --parallel 4
ctest --test-dir build/gfortran --verbose --output-on-failure
```

The preparation script records the initial migration and requires the original
source fixtures before their removal from Git. Ordinary runs use the resolver
and never regenerate baselines.

## GitHub Actions

[Regression run 46205817726](https://github.com/hge-iph/mgb-core/actions/runs/46205817726)
passes on implementation commit `9d16d6a77513957a64dfa98093c77f246fb74d17`.
The Ubuntu 24.04 runner reports GNU Fortran 13.3.0
(`13.3.0-6ubuntu2~24.04.1`). The explicit cold release download and integrity
verification, CMake Release build, 33 harness unit tests, architecture check,
and both routing regressions all pass. The workflow uses the public asset
without repository secrets. Subsequent evidence-only documentation records
these completed checks.
