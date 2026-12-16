# Magdalena regression data v1

> Historical upstream release record: [original revision](https://github.com/hge-iph/mgb-core/blob/23f1a395d2c2c97baab744d8af814a53dedfdffe/.dev/pr/regression-data-v1.md). Current river-extension behavior and validation are recorded in [river-extensions-review.md](river-extensions-review.md).

Pinned inputs and expected outputs for both Magdalena routing regressions at
source commit `51e3813a7a9dc417ecb96ead0948670abe5c7445` (PR #22: ISO Fortran kinds,
removal of `VOLATILE`, and `real64` model state). This release contains test
data. Model output records remain `float32`.

The seven manifest comparisons use newly generated references. Simulation
inputs, configurations, coverage, and tolerances (`atol = 1.0`, `rtol = 0.1`)
retain their existing values. Unused legacy expected products retain their
previous bytes, including empty files; `fixtures.json` lists those products.

## Provenance

- OS: Debian GNU/Linux 13 x64.
- Baseline compiler: Intel `ifx` 2026.2.0 (20261001), OpenMP enabled.
- CMake: 3.31.6, Release configuration.
- Source: `51e3813a7a9dc417ecb96ead0948670abe5c7445`.
- Cases: 458 catchments, 1,314 daily records, 1979-01-01 through 1982-08-06.

```bash
source /opt/intel/oneapi/setvars.sh --force
FC=ifx cmake -S . -B build/ifx -DCMAKE_BUILD_TYPE=Release
cmake --build build/ifx --parallel 4
python3 .dev/pr/prepare-regression-release.py build/ifx/mgb_model
```

The preparation script uses the source checkout's original fixtures and
writes a reproducible tar/gzip archive with sorted paths and normalized
metadata. It is an explicit maintenance step, separate from ordinary tests.

## Numerical drift from the previous references

| Product | Maximum absolute / relative error | Values outside previous tolerance |
| --- | --- | --- |
| `magdalena_inertial/discharge.bin` | 2.5754776 m3/s / 0.043989508 | 4 |
| `magdalena_inertial/level.bin` | 0.0011901855 m / 1.8781108e-05 | 0 |
| `magdalena_inertial/total_water_storage.bin` | 0.013763428 mm / 5.5138386e-05 | 0 |
| `magdalena_inertial/flooded_area.bin` | 0.001953125 km2 / 9.1851123e-05 | 0 |
| `magdalena_muskingum/discharge.bin` | 0.0234375 m3/s / 0.026703806 | 0 |
| `magdalena_muskingum/total_water_storage.bin` | 0.0016784668 mm / 4.7507057e-06 | 0 |
| `magdalena_muskingum/runoff.bin` | 0.00079345703 mm / 0.0006796335 | 0 |

Inertial discharge's maximum absolute difference occurs at catchment 303 on
1979-02-27; maximum relative difference occurs at catchment 297 on the same
date. The attached `baseline-drift.json` contains p99 errors, maximum error
locations, and counts for every compared product. These figures record the
numerical changes accepted for the PR #22 reference update.

## Integrity and layout

Archive: `magdalena-fixtures-v1.tar.gz`

SHA-256: `def82c7c798642014e12de3aec472f079525164be8409dfdb6adfa13c3d41794`

Archive roots: `magdalena_inertial/input/`,
`magdalena_inertial/expected/`, and `magdalena_muskingum/expected/`.
The tracked case configurations overlay the archive input at runtime.
The attached `fixtures.json` pins the archive and individual file hashes.

## Local verification before publication

- All 33 regression-harness unit tests pass.
- Intel `ifx` 2026.2: all four CTest entries pass using the verified archive cache;
  all refreshed comparisons are byte-identical.
- GNU Fortran 14.2.0: all four CTest entries pass with offline fixtures.
  This is additional compiler evidence; the documented GNU baseline remains 13.3.
- Strict MkDocs build and the architecture checks pass.
- Windows validation is unavailable in this local environment.

Earlier fixture releases remain available; later baseline updates receive a
new version rather than replacing this asset.

## Published-download verification

[GNU Fortran CI](https://github.com/hge-iph/mgb-core/actions/runs/46205817726)
passes with GNU Fortran 13.3.0 on Ubuntu 24.04: cold public download, archive
and per-file verification, Release build, all 33 harness unit tests, architecture
check, and both routing regressions. The implementation commit is
`9d16d6a77513957a64dfa98093c77f246fb74d17`.

Both local compiler suites pass against the public asset after publication.
A separate clean clone also passes all four CTest entries with GNU 14.2 and
another cold public download after the fixture data leaves Git tracking.
Repacking produces the identical archive hash, and every input and preserved
legacy product matches its original source bytes.
