# Regression fixture release assessment

Assessment date: 2026-11-30. Both candidates remain local. The tracked
`tests/regression/fixtures.json` still pins Magdalena v1; no release asset or RS CI
job was created.

## RS sample

Use six hourly intervals on the complete 8,649-catchment network for the first
routing fixture. The 48-hour window adds duration but no required feature class
that the six-hour sample misses. Keeping the network preserves all source channel
paths, 22 prescribed-discharge locations, 317 wind-stress locations and 1,031
non-self lateral connections. A spatial reduction would need new cut-boundary
conditions and separate coverage evidence.

Seven cases exercise natural routing, prescribed discharge, external stage, wind,
open connections, controlled overbank connections and their combination. The
regional checks require feature response, both outlet flow directions, active and
closed lateral paths, and nonzero lateral momentum at checkpoints. Focused CTest
contracts supply controlled zero, signed/shortage discharge and cardinal wind
events. Source wind speed is controlled numeric forcing because its measurement
height is unverified. Controlled stage, overbank sills and prescribed runoff are
identified in each bundle manifest.

Nine fresh-process continuation checks per run use actual production hotstart
files. Seven retain the original origin; two combined-feature checks restart at a
new origin, reload the production series and begin at local step 1. Loaded state,
resumed routing state, accepted forward/reverse volumes and boundary diagnostics
match exact controls. Independent timestamp-based calculations verify the first
resumed Q integral, stage and wind projection. A matching-origin in-memory control
separates serialization equivalence from time-coordinate arithmetic effects.

The six-hour suite passes GNU Release, GNU Debug with bounds/FPE checks, and Intel
ifx. GNU Debug also matches the GNU Release local expectations exactly. Each run
rejects nine missing, malformed, nonfinite or geometry-incompatible checkpoints
with the intended production diagnostic. Maximum six-hour catchment closure error
across these builds is about `1.20e-6 m3`; maximum independently computed
external-domain error is about `3.54e-4 m3`. All 8,649 saved volumes and discharges are seeded exactly,
without activating a depth floor. This establishes routing with prescribed land
exchange; whole-model land/ET restart equivalence remains unassessed.

| Local product | Six hours | 48 hours |
| --- | ---: | ---: |
| Input/comparison bundle, uncompressed | 81.7 MB | 90.5 MB |
| Expected products, uncompressed | 34.3 MB | 261.3 MB |
| Input/comparison bundle, compressed | 22.1 MB | 26.8 MB |
| Expected products, compressed | 16.9 MB | 132.4 MB |
| Seven uninterrupted driver calls | 8.1 s | 26.5 s |

Sizes use decimal MB. Timings are one observed GNU Release pass, include process
startup/static input loading, exclude conversion/reporting/restart/rejection runs,
and are affected by filesystem cache. A warm six-hour repetition took 2.8 s for
the seven calls. These are workload measurements rather than a stable speed ratio.
Scratch run directories also retain copied inputs,
checkpoints, controls and rejection cases; their size is not the fixture download
size.

Common static/seed input is 9.98 MB and is currently copied into each local case.
A release layout should store it once with small case overlays and materialize
working directories after extraction. Saved RS trajectories serve descriptive
comparison only and can be a separate optional artifact. Public outputs should
retain stable entity maps, real64 layout and explicit schema/byte order. The
current local expectations require exact equality; a portable release still needs
reviewed trajectory tolerances informed by compiler comparisons, separate from
conservation and exact same-build restart requirements.

Promote RS as a separate versioned asset after reviewing the local trajectories,
finalizing the common/overlay layout and selecting a supported-compiler comparison
contract. Bind the asset to the reviewed source revision, exact inventory and
SHA-256, then validate extraction and a cold download through the fixture resolver.
Keep Magdalena downloads independent. Regional CI remains a later decision after
the fixture contract is settled.

Local RS reports and commands are documented in
[the implementation plan](../plans/river-flux-rs-regression.md).
The final bundle `scratch/rs-routing-55ea40d-6h/` records clean implementation
revision `55ea40d777451658caf95f37f65129a0516d731d`, exact source hashes and an
integrity-checked inventory. Its GNU report and explicit expected-output replay
use `scratch/rs-routing-55ea40d-6h-{gnu,replay}/report.{json,html}`.

## Magdalena v2

Recommend a v2 fixture for the corrected Muskingum–Cunge equations. Preserve the
v1 release and its historical source revision. The local candidate keeps all 35
archive paths; 34 files are byte-identical. Only
`magdalena_muskingum/expected/discharge.bin` changes. Its corrected ifx reference
has SHA-256
`12d8909fc205a7a202e27c5ee2da3b9d7b023362d3d2c4f702cf51cdcb61dcb3`.
Muskingum runoff/TWS and every inertial reference remain unchanged. Tracked case
configurations remove two disabled retired keys; physical parameters and comparison
tolerances are unchanged.

The reproducibly packed local `magdalena-fixtures-v2.tar.gz` is 33,601,887 bytes,
with SHA-256
`5d1e2e55fe5d0e76c52060ec2e83d00387eb8e5df65bb077537d6df334cd8a97`.
An extraction/read-back check verifies its complete inventory. Both basin cases
pass against the candidate under GNU Release, trapped GNU Debug and Intel ifx:
six successful comparisons. MC discharge is exact for ifx; GNU maximum absolute
difference is `0.001953125 m3/s`, with no values outside the existing tolerances.
The final integrated-flux implementation's MC discharge, runoff and TWS are also
byte-identical to the preceding corrected outputs on each compiler.

Candidate archive, local-only metadata, provenance, six comparison reports and the
final-implementation output comparison are retained under
`scratch/magdalena-v2-candidate/`. The candidate was constructed from the retained
corrected ifx output and independently built source snapshot `f96d521`; the later
implementation comparison verifies the unchanged MC results.

Publication and the tracked pin change belong together after the final source
revision and scientific reference review. Validate the new accessible asset with a
cold resolver download and the supported CI matrix. Local GNU 14.2 and ifx 2026.2
results supplement the documented GNU 13.3 baseline; Windows was unavailable.
The unchanged v1 MC comparison remains the sole failure in the current 60-test
suite, making the intentional reference change visible.
