# Integrated river fluxes and local RS routing regression

Current scope: the 2026-12-02 scientific rollback supersedes the conservative
MC, donor-limit, added-connection and companion-restart work recorded below.
The [current plan](river-extensions.md) defines retained general prescriptions and wind.
Magdalena v3 remains the proposed next reference release; its inertial
reference must include the separate junction-width fix. The restored MC
method uses the existing upstream reference. Historical measurements and
commands below describe the pre-rollback investigation.


Status: implemented locally for PR #28. Public output flags/products, immutable
RS release promotion, fixture pin changes and a regional CI job remain deferred.
The existing Magdalena fixture and tolerances remain unchanged.

Current validation scope: architecture enforcement and regression checks, with
only the upstream CTest registrations retained. The RS driver remains a manual,
explicit build target. Earlier standalone feature-contract suites have been
removed; references to their results below describe historical evidence.

## Accepted transfer diagnostics

`river_diagnostics` owns real64 `channel_forward_volume`,
`channel_reverse_volume`, `lateral_forward_volume` and `lateral_reverse_volume`,
in m3 per outer interval. Positive channel direction follows the outgoing routing
face, including external outlets. Positive lateral direction follows each ordered
`from`/`to` record. Parallel and channel-adjacent connections remain distinct.
Forward/reverse magnitudes remain separate when a face reverses within an interval.

`river_step` resets all interval diagnostics before MC or inertial advancement.
MC records actual accepted outgoing segment volumes, including natural, controlled
and shortcut reaches. Its reverse magnitude remains zero under its nonnegative
flow contract. Inertial records accepted Q times each hydraulic duration after
joint donor limiting. Inactive channels remain zero. These diagnostics are
independent of output flags and packing; no interval accumulator enters restart
state. Public binary products and output-namelist additions are optional future
work. The local driver writes the internal diagnostics directly.

Earlier focused contracts independently closed per-catchment MC confluence budgets
and inertial competing-donor budgets. They covered zero flow, shortage, signed
reversal, external-stage inflow, interval reset, inactive channels and repeated
packing. Those branch-specific suites are outside the current registered scope.

## Local data and production path

`tests/regression/prepare_rs_routing.py` converts an explicitly supplied local
`Input`/`Output` source directory into a fresh destination. It never overwrites a
source or existing bundle. All generated data/results live under ignored runs
or build directories. Each bundle contains a checksummed exact file inventory,
source input/output hashes, conversion/driver/runner hashes, case identity and
controlled-forcing assumptions. There is no download URL or published oracle.

The network retains all 8,649 catchments and ordinary channel topology. Production
static adapters read the converted `mini.gtp`, vegetation/soil parameters and
100-point floodplain grids. Production preparation retains its existing minimum
reach length, slope conversion and geometry equations. Production boundary, wind
and connection adapters read the feature inputs. `rs_routing_driver` uses the
existing `prepare_routing`/`advance_river_system` facade path with prescribed land
exchange. It does not run land/ET initialization or manufacture terrestrial HRUs.

The common valid source window has 49 samples, records 2712–2760, from source-clock
2025-10-21 23:00 through 2025-10-23 23:00. The default short sample advances six
hours; `--hours 48` retains the full available window. The final sample closes the
last interval. Active `PARHIG.hig` origin/timestep, checked Q timestamps and the
positional wind clock must agree. Source timezone remains unspecified.

Discharge explicitly uses all 22 columns of `QSUBST_hora_comDadosONS.PRN`, with
labelled instantaneous linear interpolation. The active all-missing file remains
identified in provenance and is not used. Wind preserves all 317 positive sparse
coefficients times `1e-6`, shared meteorological FROM direction, and recorded
numeric speed. Source height remains unverified: these are controlled numeric
wind tests, while the external core contract remains 10 m.

All 1,031 non-self source lateral records retain stable IDs/order and parallel
paths. The manifest accounts for all 36 self records. Width is 50 m, Manning n is
0.03, distance comes from the source, and open sill is the maximum endpoint
channel-bed elevation (`COTA Z0 - bankfull_depth`). Both source threshold columns
remain unused. Overbank mode and selected high sills are controlled scenarios.

## Seed, exchange and case coverage

Saved output record 2711 ends at the first forcing interval start. Each saved
float32 volume is promoted exactly to real64 and remains authoritative; saved Q
is retained, with appropriate outgoing histories and explicit zero initial lateral
momentum. A fixture precondition verifies a positive-width production volume
bracket before the production geometry lookup. The facade exposes the existing
lookup, area cap and depth floor through `update_routing_geometry`, using unchanged
formulas. The driver rejects unrepresentable seeds and floor activation. The seed
audit records volume/Q identity, derived geometry and differences from saved stage.
Saved RS trajectories remain comparison data, separate from local core expectations.

Seven cases share the seed: natural, all-22 discharge, external stage, sparse wind,
open connections, controlled overbank connections and combined features. Stage
alternates the saved outlet level by +/-5 m hourly. Combined adds spatially uniform
controlled positive runoff varying each hour. Throughfall, potential open-water ET
and infiltration are zero in this increment. Thus regional budget checks cover
routing plus prescribed runoff and external stage exchange, without asserting
vertical land/floodplain coupling correctness.

Coverage checks require observable feature responses, both external outlet flow
directions, active and closed overbank paths, and nonzero connection momentum at
every lateral checkpoint. A window that misses required coverage fails. Earlier
focused contracts supplied controlled zero, signed and shortage-Q events and
zero, reversed and quarter-turn wind evidence. Those tests have been removed;
the regional runner retains its recorded Q/wind samples and coverage checks.

## Restart and independent budgets

Each case performs actual production `write_hotstart`/`read_hotstart` in separate
processes at a completed outer interval. The main runoff and nine-field real64
inertial files and geometry-bound connection companion are exercised. All nine loaded real64 hydraulic fields,
routing state and connection momentum, resumed state, directional accepted volumes
and forcing audits must match exact controls. Interval diagnostics reset after
loading and do not persist in checkpoints.

The original-origin control retains global interval indices. Combined cases also
restart with a new simulation origin and local step 1, reloading production series.
An independent Python audit computes timestamped Q trapezoid integrals, stage
samples and wind projections at the first resumed physical interval. An
uninterrupted in-memory control reloads the same new origin without checkpoint
serialization. This separates floating point time-coordinate drift from restart
state loss; exact equality is required against the matching-origin control.
Differences from the original-origin trajectory are reported explicitly.

This covers routing with prescribed exchange. It does not establish whole-model,
land/ET or full executable restart equivalence, and it does not fill omitted
checkpoint histories from copied state. Whole-model state completeness remains
future work.

Checkpoint failure checks require the intended production diagnostic as well as a
failed exit. They cover missing/malformed/nonfinite main payloads, missing/malformed
connection companions and changed geometry. A five-byte inertial file was accepted
by the former GNU direct reader. Both existing main payload readers now verify
exact file size with wide storage-unit-aware arithmetic, read status and finite
values. Writers replace their single-record files so trailing bytes are removed.
The valid layouts and signed land-store policy remain unchanged.

Every interval reconstructs catchment continuity from the new accepted directional
volumes, known runoff and topology. Lateral internal debit/credit uses the same
physical volume with opposite signs. A separate domain calculation uses storage,
runoff and external outlet transfer only. Reports include maximum cell residual
and ID, signed/absolute residual sums and independent external-domain residuals.
The numerical budget bound scales with storage/transfer magnitude; it is separate
from trajectory comparison. Local expectations use exact native real64 equality;
no regional cross-compiler trajectory tolerance has been selected.

## Commands and artifacts

From the repository root, with the legacy data available locally:

```bash
cmake --build build/gfortran --target rs_routing_driver -j4
python3 tests/regression/prepare_rs_routing.py \
  --source /workspace/mgb_rs_legacy/mgb-hora \
  --destination runs/rs-routing-local-6h --hours 6
python3 tests/regression/run_rs_routing.py \
  --bundle runs/rs-routing-local-6h --runs runs/rs-routing-local-6h-gnu \
  --exe build/gfortran/rs_routing_driver --compiler /usr/bin/gfortran \
  --write-expected runs/rs-routing-local-6h-expected-gnu
```

A repeated run uses a fresh `--runs` path and `--expected` with the existing local
expectation directory. GNU Debug can compare with GNU Release expectations. Intel
results receive independent exact restart checks and a descriptive compiler
comparison; cross-compiler expectations require review. Each run writes
`report.json`, an offline interactive `report.html`, real64 state/flux/forcing/boundary
records, channel/lateral/boundary maps, budgets and actual checkpoints. Expected outputs
bind the bundle hash, dimensions, layout and inventory. The runner verifies the
bundle inventory before execution.

For 48 hours, repeat conversion/run with fresh destinations and `--hours 48`.
Time shortening preserves the full network. A spatial subset would require explicit
cut boundaries and coverage evidence. Storage/runtime and coverage measurements
in the validation report guide the later release assessment.

## Deferred scientific and release work

The separate full coupled RS pilot retains its failure at catchment 738 and the
170 all-water-HRU diagnostic. Issues #30–#32 retain their land/water/init scope;
#23 retains stage-area-volume behavior and #24 retains width treatment. No fixes
for those issues, legacy rating laws, forecasts or operating rules enter this work.

RS release promotion, pinned fixture metadata and regional CI remain deferred to
reviewed coverage/runtime/storage evidence. The active Magdalena v2 fixture pin
and tolerances remain unchanged. The MC discharge comparison remains visibly
failing; the [proposed v3 release](../pr/fixture-release-assessment.md#magdalena-v3)
requires scientific review and preparation from the published v2 inputs.
