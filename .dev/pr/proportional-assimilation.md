# Per-site proportional discharge assimilation

Interior discharge observations accept an optional numeric proportional gain.
The existing response timescale controls integral feedback. Zero gain retains
the preceding controller and remains the default. Positive gains use the tested
incremental PI update in the shared inertial and Muskingum–Cunge correction
routine. The correction enters continuity with the existing water-availability
handling and accounting.

```text
# boundary_id catchment role condition mode series_id timescale_seconds kp
gauge8315 8315 prescription discharge instantaneous observed 3600 4
```

The labelled header identifies the final column, so the retired unlabelled
numeric flow limit remains an input error. Gains are finite and nonnegative.
Stage rows accept zero as a placeholder. Downstream hydraulic records retain
their existing format. Gains require site-specific assessment; the example
reproduces the earlier experimental gain rather than prescribing a default.

Each PI site retains its preceding discharge residual alongside the total
artificial flow. Missing observations freeze both quantities. Accepted water
feeds back during observed intervals; water shortages during a gap preserve
the held estimate. Positive-gain restart records add the preceding residual as
a fourth field. Earlier three-field records restore the flow with zero
proportional history. Integral-only and stage records keep the three-field format.

## Validation

Validation ran on Ubuntu 26.04.1 LTS x86-64, Linux 7.0.0-44-generic, GNU Fortran
13.3.0 and Intel ifx 2026.2.0. Existing Release CMake build trees were rebuilt
with `cmake --build build/gfortran -j6` and `cmake --build build/ifx -j6`.

- Both builds pass. Both eight-test CTest suites pass seven tests, including
  model settings, routing contracts and Magdalena Muskingum. The existing
  Magdalena inertial fixture mismatch remains; its reference is unchanged.
- The standalone RS field, flux and restart verifier passes on both compilers.
  Its expanded restart check uses connected cells 7929 and 7966 with distinct
  gains, a simultaneous stage gap, resumed discharge observations and reordered
  checkpoint records.
- Sixteen full-domain 720-hour GNU cases cover four natural-flow gauges, cold
  and warm initial states, and gains zero and four. Discharge, level and both
  water ledgers match the archived integral and PI experiments byte for byte.
- Seven disabled-feature output streams on each compiler match the binaries
  saved before this change byte for byte.
- Input checks cover the numeric column with optional roles, omitted and zero
  gains, malformed headers, retired flow limits, invalid gains, stage placeholders,
  resumed updates, withdrawal shortages and earlier restart formats.
- Architecture, Fortran formatting, `git diff --check` and strict MkDocs checks pass.
  The existing river contract file received layout cleanup with unchanged
  unit-depth face inputs. CTest registrations remain unchanged.

Investigation scripts, logs and output digests are under `runs/pi-implementation/`.
The implementation reproduces the earlier PI experiment, whose natural-rise gap
benefits were mixed. Site gains and simultaneous assimilation accuracy remain
subjects for scientific calibration and validation.
