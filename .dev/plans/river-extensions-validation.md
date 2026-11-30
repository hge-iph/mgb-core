# River correction validation — 2026-11-30

Environment: Debian GNU/Linux 13 x64, CMake 3.31.6, GNU Fortran 14.2.0,
Intel ifx 2026.2.0. Builds use the existing Release flags; GNU Debug additionally
uses `-fcheck=all -fbacktrace -ffpe-trap=invalid,zero,overflow`.

## Compiler and lifecycle results

```bash
cmake --build build/gfortran -j4
ctest --test-dir build/gfortran --output-on-failure -j4
cmake --build build/ifx --clean-first -j4
ctest --test-dir build/ifx --output-on-failure -j4
cmake --build build/gfortran-issues -j4
ctest --test-dir build/gfortran-issues --output-on-failure -j4
PATH=/tmp/mgb-readability-venv/bin:$PATH python3 scripts/check_fortran_format.py src tests/science
python3 scripts/check_fortran_architecture.py
python3 -m unittest discover -s tests/architecture
/tmp/mgb-readability-venv/bin/mkdocs build --strict
```

Each compiler configuration has 53 CTests: 52 pass; only the old MC discharge
comparison fails. Both complete full-basin simulations, including trapped GNU
Debug. All 51 non-basin tests pass. The executable lifecycle exercises combined
inertial features, versioned geometry-bound connection restart, strict input failures, MC zero
release, unchanged land runoff and the required MC checkpoint companion.
Architecture checks cover 43 source files and 42 Python tests. Formatting and
strict MkDocs pass.

Final full-suite logs for the connection-contract follow-up are
`/tmp/river_contract_gfortran_tests.log`, `/tmp/river_contract_ifx_tests.log` and
`/tmp/river_contract_gfortran-issues_tests.log`. Retained MC runs are
`/tmp/mgb-regression-g34c0l5k` (GNU), `/tmp/mgb-regression-qvlt4jo7` (ifx) and
`/tmp/mgb-regression-o8qtzqq5` (GNU Debug). The corresponding build logs use
`/tmp/river_contract_<build-directory>_build.log`.

The follow-up changes connection serialization, focused tests and documentation;
scientific formulas remain unchanged. Discharge, runoff and terrestrial TWS are
byte-identical to the earlier corrected runs for each compiler configuration
(`/tmp/mgb-regression-lsz3o9pt`, `/tmp/mgb-regression-7fs34xcq` and
`/tmp/mgb-regression-ubz_tk_p`, respectively). The pinned fixtures and comparison
tolerances remain unchanged.

## Budget evidence

Focused MC tests close confluence/shortage/zero-release budgets and the natural
`K*(X*Qin+(1-X)*Qout)` identity within `1e-10 m3`. A 0.75 s knot lies inside a
0.5–1 s segment. Split outer intervals retain the exact accepted integral and
continued endpoint history. Two successive outer intervals with evaporation
verify loss-adjusted upstream history and conservation. Initial K bounds,
X=0.5 and pulse/ramp positivity are exercised.

A zero-release donor accumulates 8 m3 before an actual checkpoint write/read and
24 m3 after continued routing. Real64 stores and the natural receiving reach's
continued Q are identical to uninterrupted pure routing. Missing, incompatible
and malformed checkpoint cases fail as expected.

Focused inertial tests close channel-plus-competing-connection budgets within
`1e-10 m3`. A plain no-feature donor with 1 m3 accepts exactly 1 m3 rather than
clipping negative storage. Reverse donors and no circular incoming credit are
checked. Inactive deficit budgets remain untouched. Vertical fluxes exhausting
water are rejected explicitly. Zero wind uses the same algorithm and gives
identical trajectories.

The combined inertial case uses sparse wind, an internal prescribed discharge,
an external stage boundary and simultaneous open/overbank exchange. It checks
requested, accepted and absolute unmet m3 against independently accumulated
substep volumes, compares donor fractions and every catchment's continuity to
the accepted transfers within `1e-10 m3`, and requires multiple hydraulic substeps.
The prescribed discharge changes from +4000 to -4000 m3/s at 2 s inside a 4 s
outer interval. Both signs encounter donor shortages; the absolute deficit
exceeds the absolute signed requested-minus-accepted volume. Initially reverse
open and overbank flows compete with the stage outlet and prescribed transfer.
A second interval reverses the external-stage flow and compares continuation
after actual connection-companion write/read with uninterrupted routing.

The connection companion has a required noncomment version marker and exact
real64 ordered-geometry identity. Whole-record permutation and full-precision
round-trip pass. Rejection cases cover IDs-only permutation, reversed orientation,
a changed endpoint or mode, one-ULP changes to width/distance/roughness, changed
sill, missing/duplicate/unknown IDs, old format, nonfinite geometry/Q, missing or
extra fields, slash/repetition/comment shortcuts and overlong records with hidden
trailing fields. The executable lifecycle verifies serialized geometry fields
and rejects a changed input width before successfully loading the valid checkpoint.

The GNU full MC basin transfers `4.4367551648937625e13 m3` cumulatively over all
faces. Natural component reconciliation totals -0.009962685808 m3 signed and
0.022326767412 m3 absolute; maximum single reconciliation is
`2.384185791e-7 m3`. Absolute correction/transfer is about `5.03e-16`.
Intel transfers `4.43675516491176e13 m3`, with -0.010534439783 m3 signed,
0.022269239198 m3 absolute and `1.788139343e-7 m3` maximum reconciliation.
These are checked roundoff corrections, using the scale-derived 128-epsilon
bound, rather than an empirical storage floor.

## Reference comparison and deliberate numerical change

The unchanged fixture is `regression-data-v1`, source revision
`51e3813a7a9dc417ecb96ead0948670abe5c7445`, archive SHA-256
`def82c7c798642014e12de3aec472f079525164be8409dfdb6adfa13c3d41794`.
The same inputs use tracked configuration overrides with retired keys removed.

Against this reference, corrected GNU MC discharge has:

- maximum absolute difference: 56.685546875 m3/s;
- p99 absolute difference: 16.053603515625 m3/s;
- p99 relative difference: 0.01077456010633;
- maximum relative difference: 1 near dry flow;
- 146444 values outside the unchanged strict absolute-OR-relative tolerance.

Intel and GNU Debug retain the same comparison count and displayed maximum.
Runoff and terrestrial total-water-storage files remain byte/value exact.
The inertial regression passes its existing comparisons. No claim of default
byte identity is made for the corrected always-on algorithm.

The changes are scientific as well as architectural: MC water stores now obey
segment-integrated budgets, cold-start storage follows the MC relation, bounded
losses persist in upstream history, discontinuous traces retain storage continuity,
and K is adjusted into the nonnegative coefficient range. The old range produced
`c_current=-0.007250660933` and a material 0.587943306 m3 deficit at catchment 113.
Preserving that behavior or clipping its consequences was rejected. New reference
outputs require explicit scientific review before merge; the old comparison is
kept failing rather than masking this change.
