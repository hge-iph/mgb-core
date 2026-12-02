# Regression fixture release assessment

Current scope: the 2026-12-02 scientific rollback supersedes the conservative
MC, donor-limit, added-connection and companion-restart work recorded below.
The [current plan](../plans/river-extensions.md) defines retained general prescriptions and wind.
Magdalena v3 remains the proposed next reference release; its inertial
reference must include the separate junction-width fix. The restored MC
method uses the existing upstream reference. Historical measurements and
commands below describe the pre-rollback investigation.


Assessment date: 2026-11-30; proposal revised 2026-12-01 after the upstream rebase.
RS remains local and Magdalena v3 is proposed. The tracked
`tests/regression/fixtures.json` pins the published `regression-data-v2` release
from source `771bc41989a360fbb91333e27b9881e0129b4d19`. That release supplies
absolute model parameters and retains the earlier MC equations. The corrected
MC reference belongs in a new `regression-data-v3` release. This proposal leaves
the active pin unchanged; no v3 release asset or RS CI job has been created.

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
closed lateral paths, and nonzero lateral momentum at checkpoints. Earlier focused
contracts supplied controlled zero, signed/shortage discharge and cardinal wind
evidence; those branch-specific tests have since been removed. Source wind speed
is controlled numeric forcing because its measurement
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
The final bundle `runs/rs-routing-55ea40d-6h/` records clean implementation
revision `55ea40d777451658caf95f37f65129a0516d731d`, exact source hashes and an
integrity-checked inventory. Its GNU report and explicit expected-output replay
use `runs/rs-routing-55ea40d-6h-{gnu,replay}/report.{json,html}`.

## Magdalena v3

Propose `regression-data-v3` with asset `magdalena-fixtures-v3.tar.gz` for the
corrected Muskingum–Cunge equations. Releases v1 and v2 retain their published
assets and historical source revisions. The new candidate starts from the pinned
v2 archive, SHA-256
`6bb3196ec6c68f3a42cdc038a4afccda5a8940d299f6cb0d51534145e0e3150a`,
and preserves its absolute parameter inputs, 458 catchments, 1,314 daily records
and existing comparison tolerances (`atol = 1.0`, `rtol = 0.1`). The current v2
inventory contains 17 paths, including seven compared outputs.

The intended numerical change is MC discharge, following review of constrained K,
segment-integrated storage and loss-adjusted endpoint history. GNU 14.2 and ifx
2026.2 Release runs of the rebased implementation complete both Magdalena cases.
The inertial comparison passes; MC discharge exceeds the v2 tolerance at 146444
values, with maximum absolute difference 56.685546875 m3/s. MC runoff and
terrestrial TWS match the v2 references exactly. These results establish the
current drift; final release generation verifies every retained reference and
records any changes explicitly.

The current corrected ifx discharge has SHA-256
`12d8909fc205a7a202e27c5ee2da3b9d7b023362d3d2c4f702cf51cdcb61dcb3`.
This is an output-file hash. The v3 archive size, archive hash and complete
per-file inventory remain to be generated from the reviewed final source.

### Historical candidate evidence

The pre-rebase local candidate was stored under
`runs/magdalena-v2-candidate/`, with an archive historically named
`magdalena-fixtures-v2.tar.gz`. It used the older 35-path v1 layout and had
SHA-256 `5d1e2e55fe5d0e76c52060ec2e83d00387eb8e5df65bb077537d6df334cd8a97`
and size 33,601,887 bytes. Those identifiers describe that historical artifact;
they are neither the published v2 archive nor the proposed v3 archive.

The earlier candidate retained corrected ifx output and source snapshot `f96d521`.
Its extraction check and six basin/compiler comparisons supplied local evidence:
ifx MC discharge was exact and GNU maximum absolute difference was
`0.001953125 m3/s`. That evidence predates the upstream rebase and the current
test-registration scope.

### Release preparation

V3 preparation records the reviewed source revision, exact compiler environment,
input provenance, complete inventory and new archive SHA-256. The local staging
destination is `runs/magdalena-v3-candidate/`. Scientific review covers the
changed MC hydrograph before reference acceptance. Publication and the tracked
pin change occur together after extraction/read-back validation, both routing
comparisons, a cold resolver download and the supported CI matrix. Local GNU
14.2 and ifx 2026.2 results supplement the documented GNU 13.3 baseline; Windows
was unavailable for the local checks.

The registered suite retains eight upstream tests, with the retired reservoir
test removed. The MC discharge comparison against published v2 remains its sole
failure while the v3 proposal awaits review and preparation.
