# River correction validation — 2026-11-30

Current scope: the 2026-12-02 scientific rollback supersedes the conservative
MC, donor-limit, added-connection and companion-restart work recorded below.
The [current plan](river-extensions.md) defines retained general prescriptions and wind.
Magdalena v3 remains the proposed next reference release; its inertial
reference must include the separate junction-width fix. The restored MC
method uses the existing upstream reference. Historical measurements and
commands below describe the pre-rollback investigation.


Historical report: the compiler results and standalone contract checks below
describe the pre-rebase validation snapshot. Current test development focuses on
architecture enforcement and regression checks. The branch-specific standalone
suites have been removed; eight upstream CTests remain after removal of the
retired reservoir test. The current pin is published Magdalena v2, and the
[release assessment](../pr/fixture-release-assessment.md#magdalena-v3) proposes v3
for the corrected MC reference. Historical v1 and local-candidate identifiers
below retain their original meaning.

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

Each compiler configuration has 60 CTests: 59 pass; only the old MC discharge
comparison fails. Both complete full-basin simulations, including trapped GNU
Debug. All 58 non-basin tests pass. The executable lifecycle exercises combined
inertial features, versioned geometry-bound connection restart, strict input failures, MC zero
release, unchanged land runoff and the required MC checkpoint companion.
Architecture checks cover 43 source files and 42 Python tests. Formatting and
strict MkDocs pass.

Final full-suite logs are `/tmp/rs_gfortran_tests.log`, `/tmp/rs_ifx_tests.log`
and `/tmp/rs_gfortran_debug_tests.log`. Retained MC runs are
`/tmp/mgb-regression-ur4m_la7` (GNU), `/tmp/mgb-regression-57y6o6t5` (ifx) and
`/tmp/mgb-regression-3kuc2eer` (GNU Debug). Build logs are
`/tmp/rs_gfortran_build.log`, `/tmp/rs_ifx_build.log` and
`/tmp/rs_gfortran_debug_build.log`.

The accepted-volume/local-regression increment adds diagnostics, a geometry lookup
facade operation and checkpoint integrity validation. Scientific formulas remain
unchanged in this increment. Discharge, runoff and terrestrial TWS are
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


## Accepted directional volumes and local RS evidence

The interval owner resets real64 accepted forward/reverse channel and lateral
volumes before both routing methods. MC uses accepted segment water debits;
inertial uses accepted Q times hydraulic duration after joint donor limiting.
Focused contracts close independent per-catchment confluence/shortage budgets,
cover reversals and stage inflow, and check interval reset, zero/inactive faces and
packing independence. No public output flags/products were introduced.

Both single-record main checkpoint readers now reject wrong lengths, failed reads
and nonfinite payloads, using int64 arithmetic and storage/file-unit-aware lengths.
This closes an observed GNU failure: a five-byte inertial file previously resumed
successfully. Writers replace/truncate files. Six synthetic short/long/nonfinite
payload tests and a rewrite test pass on all three compilers. Signed land stores
and valid binary layouts remain unchanged.

The seven full-network local routing cases pass on GNU Release, trapped GNU Debug
and ifx Release over six hours. The complete 48-hour window passes on GNU Release.
The source seed retains all 8,649 saved float32 volumes and Q values exactly in
real64. Compiled production lookup gives stage RMSE `0.00099995653786211 m` versus
saved stage, minimum depth `0.0025397472 m`, positive-width volume brackets for
every catchment and zero depth-floor activations. Original source files and v1
fixtures remain unchanged.

Each short compiler run completes nine fresh-process restart checks: seven cases
split after three hours, plus combined new-origin/reloaded-series splits after
one and three hours. All nine real64 hydraulic payload fields, connection momentum,
continued routing state, directional volumes, boundary requested/accepted/unmet
volumes and forcing records match exact controls. GNU Debug and a repeated GNU
Release run also match local GNU expected products exactly. Nine intended
checkpoint rejection diagnostics pass per run. These checks cover routing with
prescribed exchange, not full executable land/ET restart equivalence.

Independent timestamp audits reproduce first-resumed Q integrals, stage samples
and wind projections. Original-origin continuation is exact. Rebased continuation
is exact against an uninterrupted control that reloads the same new origin;
time-coordinate arithmetic changes the trajectory relative to retaining the
original origin. At 48 hours the one-hour rebase yields maximum state difference
`0.0003552734851837158` and maximum scaled difference `1.6172553632244892e-8`.
These differences remain explicit; no cross-compiler or rebase trajectory tolerance
was fitted. The six-hour ifx/GNU descriptive comparison has maximum state difference
`7.152557373046875e-7` and maximum directional-volume difference
`7.897615432739258e-7`; it is not an acceptance oracle.

The six-hour maximum per-catchment continuity residual is below `1.20e-6 m3`
across all three compilers (GNU `9.33511182577007e-7 m3`). GNU's independent
external-domain residual is below `3.55e-4 m3`; the 48-hour GNU maxima are
`9.797513484954834e-7 m3` per catchment and `6.191134452819824e-4 m3` for the
external-domain calculation. Reports also retain residual catchment IDs and sums
of absolute residuals. Every boundary's signed accepted volume is checked against
its channel forward-minus-reverse integral each interval. Six-hour discharge and
combined cases diagnose approximately `3.1263e7` and `3.1313e7 m3` of absolute
unmet prescribed boundary volume.

Open connections activate 1,029 of 1,031 configured paths. The six-hour overbank
case activates 718 paths and leaves 313 closed; combined activates 765 and leaves
266 closed. Three-hour checkpoints retain nonzero momentum on 1,029 open, 701
overbank and 763 combined connections. The longer window activates 724 overbank
paths. Controlled zero/signed/shortage-Q and wind cardinal events remain paired
focused-contract coverage; historical regional Q/wind samples were preserved.
Throughfall, ET and infiltration are zero, so regional budgets cover routing,
prescribed runoff and external exchange without claiming vertical-coupling fixes.

Retained finished short reports are under
`runs/rs-routing-local-6h-validated-{gnu,debug,ifx}/report.{json,html}`. The
48-hour report is `runs/rs-routing-local-48h-gnu/report.json`. Commands and
scope are in [the local implementation plan](river-flux-rs-regression.md).
`/tmp/rs_local_6h_validated_{gnu,debug,ifx}.log` records the finished short runs;
`/tmp/rs_local_48h_gnu.log` records the long run. The driver/runner keep actual
checkpoints, native real64 products and channel/lateral/boundary maps beside each
report. `runs/rs-routing-compiler-comparison.json` contains compiler drift.
These pre-commit bundles record the base revision plus source snapshots/diff;
the final `runs/rs-routing-55ea40d-6h/` bundle records clean implementation
revision `55ea40d777451658caf95f37f65129a0516d731d`. Its GNU run passes all seven
feature cases; the explicit replay matches their expected products exactly.
Both runs pass nine restart checks and nine intended checkpoint rejections. Reports are under
`runs/rs-routing-55ea40d-6h-{gnu,replay}/report.{json,html}`.

The [fixture release assessment](../pr/fixture-release-assessment.md) recommends a
six-hour full-network RS sample and a Magdalena v3 release prepared from published
v2 inputs. RS remains local and v3 remains proposed; the active v2 pin is unchanged.

## Local sample storage and timing

The measured samples preserve the full network. Decimal sizes include the current
simple local layout, which stores common inputs once plus seven staging copies.
No spatial subset, release upload, fixture pin change or regional CI job was made.

| Product | Six hours | 48 hours |
| --- | --- | --- |
| Input/comparison bundle | 81.718 MB | 90.499 MB |
| Local expected products | 34.322 MB | 261.269 MB |
| Compressed bundle | 22.137 MB | 26.758 MB |
| Compressed expected products | 16.945 MB | 132.358 MB |
| Seven uninterrupted case subprocesses | 8.057 s observed | 26.465 s observed |

One common static set is `9,655,605` bytes and one seed is `326,535` bytes;
seven repeated common sets use `69,874,980` bytes in either bundle. Case overlays
and checkpoint sizes are recorded individually in
`runs/rs-routing-sample-assessment.json`, alongside restart coverage and raw
artifact sizes. Common geometry can be stored once for future release packaging.

Timings include static/seed/checkpoint I/O and shared-host/cache effects. The first
six-hour natural run took 6.155 s while its finished warm repetition took 0.533 s;
the seven warm six-hour cases total 2.815 s. These observations support shortening
the local sample while preserving explicit coverage; they are not a controlled
compiler speed comparison. Six hours retains all required regional activations and
restart checks, and reduces expected-output storage by roughly 7.6 times. Two-hour
or spatially truncated acceptance was not assessed.

Architecture (43 source files, 42 unit tests), the regression harness (37 Python
tests), Fortran formatting including the regional driver, `git diff --check` and
strict MkDocs pass. Final logs are `/tmp/rs_architecture.log`,
`/tmp/rs_architecture_tests.log`, `/tmp/rs_python_finished.log`,
`/tmp/rs_format_finished.log` and `/tmp/rs_mkdocs_final.log`.
