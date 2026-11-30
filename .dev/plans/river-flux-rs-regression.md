# Integrated river fluxes and RS regression

Status: proposed implementation scope for PR #28, following `40c561f`.

## Objective and boundaries

PR #28 will add accepted channel/lateral volume diagnostics and an RS-derived
regression suite for its four river capacities. The implementation uses the
existing routing facade, method kernels, owned diagnostics and I/O boundaries.
It adds no alternative solver or application runtime mode.

The inherited problems remain separate:

- [#30](https://github.com/hge-iph/mgb-core/issues/30): water-HRU handling and
  no-soil diagnostics.
- [#31](https://github.com/hge-iph/mgb-core/issues/31): inertial initialization.
- [#32](https://github.com/hge-iph/mgb-core/issues/32): land–water accounting.
- [#23](https://github.com/hge-iph/mgb-core/issues/23): stage–area–volume convention.
- [#24](https://github.com/hge-iph/mgb-core/issues/24): channel-face widths.

Whole-model restart equivalence requires additional assessment. This increment
retains the existing connection/MC restart contracts and makes no claim of
whole-model equivalence. Forecasting, rating curves, station offsets, reservoir
operating rules and missing-data policies remain outside the river kernels.

## Accepted-volume contract

Each outer interval has real64 forward and reverse accepted-volume magnitudes
for every channel face and every configured lateral connection, in cubic metres.
Both magnitudes are nonnegative. Net transfer is forward minus reverse; total
transport is their sum. For example, 7 m3 forward and 3 m3 reverse remains
visible as two quantities, rather than only a 4 m3 net transfer.

- Channel positive direction is the catchment's outgoing face toward its routing
  downstream catchment, or outward at an external outlet. Negative outlet
  topology values remain external markers in the mapping.
- Lateral positive direction is the configured `from` to `to` orientation.
  Parallel connections retain their distinct IDs and records.
- Inactive channels produce zeros. MC reverse volume is zero under its current
  nonnegative-flow contract. A configuration with no lateral connections has
  zero lateral entities.
- These are integrals of accepted numerical transfers. Directional totals resolve
  reversals between routing substeps/segments; they do not reconstruct unresolved
  within-substep forcing reversals or change the present integration scheme.

`river_diagnostics` owns the accumulators. Reset them once before either routing
method advances an outer interval, including the MC-only path. Accumulate MC's
actual outgoing segment volumes, including source/shortcut reaches, controlled
releases and natural routing. Accumulate inertial accepted `Q * dt` after joint
donor limiting, including external-stage inflow and all lateral transfers.
Never derive these volumes from `discharge.bin` or update them during packing.

Accumulation is independent of output flags. Output selection changes file
creation only. No accumulator is added to physical restart state: the quantities
reset at the outer-interval boundary.

## Configuration and files

Add two zero-default flags to the existing `&output` namelist:

```fortran
write_channel_flux_volumes = 0
write_lateral_flux_volumes = 0
```

Each enabled flag writes two compact binary products:

| Products | Record layout | Positive direction |
| --- | --- | --- |
| `channel_forward_volume.bin`, `channel_reverse_volume.bin` | One real64 value per catchment, per outer interval | Outgoing channel topology |
| `lateral_forward_volume.bin`, `lateral_reverse_volume.bin` | One real64 value per connection, per outer interval | Configured `from` to `to` |

All values are m3. Files use the model's native direct-access convention with
record lengths derived by `inquire(iolength=...)`, without record markers.
Fixture metadata records byte order and precision. Separate direction files
keep one scalar per entity per record and make existing comparison tools easier
to extend. Text rows for every face and timestep would substantially increase
full-network output size.

Write static mapping files beside the binary products:

```text
# channel_flux_index.txt
# column catchment downstream
```

```text
# lateral_flux_index.txt
# column connection_id from to
```

Catchments are the existing one-based core input-order indices, as in boundary
and connection inputs. The retained `mini.gtp` and conversion manifest provide
the source-data mapping. No additional persistent geometry ID is needed solely
for these outputs. Connection IDs and ordered endpoints make lateral direction
and parallel paths explicit. Maps are written once and verified against the
case inventory. With an enabled lateral output and zero connections, create
header-only maps and empty binary files rather than zero-length direct records.

Keep `boundary_fluxes.txt` unchanged. Its signed requested/accepted and absolute
unmet volumes have different meanings from the new directional accepted totals.
Extend the existing river-diagnostic output owner, renaming
`boundary_output_io` to `river_diagnostics_io` as its responsibility broadens.
File handling stays under `io/`; the runner owns output lifecycle and calls.

## RS dataset and interval

Retain all 8,649 catchments and their ordinary channel topology. Convert the
existing geometry without changing its datum, HRU percentages, calibration,
channel-width choice or stage–area–volume equations.

A source-data audit found a common complete 49-sample window:

- Source records 2712–2760, inclusive.
- 2025-10-21 23:00 through 2025-10-23 23:00 on the active model clock.
- All 22 columns in the explicitly selected
  `QSUBST_hora_comDadosONS.PRN` are nonnegative throughout that window.
- Wind speed and direction are valid throughout the same samples.

Use 48 hourly advanced intervals, with the final sample providing closing
coverage. Verify every Q timestamp, record count and the positional wind-clock
mapping before conversion. Preserve source-clock provenance rather than silently
reinterpreting these timestamps as UTC. The original active discharge file is entirely
missing values and is not silently replaced: manifests identify the ONS
alternative and its hashes. Prescribed-Q sample interpolation is an explicitly
declared fixture choice, not an inference about undocumented observation support.

Preserve the sparse 317-catchment wind mapping and shared direction series.
Convert the RS coefficient by `1e-6`; preserve meteorological FROM bearings.
Resolve source-height normalization externally. If source height remains
unverified, label use of the recorded numeric speeds as controlled test forcing,
not a qualified 10 m meteorological reconstruction. No second wind-speed stream
is introduced into core.

Map all 1,031 non-self lateral source records with stable source IDs/order and
explicit provenance. Account for the 36 rejected self-connections. Preserve
parallel and channel-neighbour paths; do not deduplicate or aggregate them.
The RS solver uses width 50 m, Manning n 0.03 and the recorded distance; its
two threshold columns are ignored. The open-case sill is derived from the
endpoint bed elevations, matching the source formula. Overbank modes and
deliberate sill perturbations are labelled controlled scenario inputs, not
observed structures or historical RS behavior.

## River-state seed

Use saved historical record 2711 as the routing snapshot immediately before
the selected window: its interval end is 2025-10-21 23:00. Preserve each saved
float32 river volume exactly when loading it into real64, and preserve saved
channel Q with its documented end-of-interval meaning. Derive stage, depth,
area and lookup index through the current production geometry convention.
Initialize both volume levels and the required channel/outer-step histories
consistently. Initial lateral momentum is explicitly zero; it is not restored
from the saved RS output.

A read-only Python reconstruction found all 8,649 saved volumes representable
in positive-width current volume-table intervals, with no bed-floor activation.
Derived stage differs from saved stage by approximately 1 mm: RMS
0.0009999565 m, range -0.0010606051 to -0.0009401791 m. The cause is consistent
with the RS level offset but has not been independently isolated. Preserving
saved stage instead would add about 19,892,826.9 m3 to the seed. Volume is
therefore authoritative for this controlled initialization.

Confirm that audit using the compiled production lookup before creating a
reference. Record raw Q/stage/volume, all derived values, any normal area caps,
precision effects, seed hashes and aggregate differences. Reject malformed,
nonfinite, negative-volume or unrepresentable records. Do not silently clip or
replace cells to make the fixture pass. Reuse the normal geometry lookup through
the routing facade; a narrow extraction/exposure may be used if necessary, with
unchanged formulas and output-identity checks.

This is a routing snapshot, not a whole-model hotstart. It does not restore
soil, canopy, linear stores, ET memory or legacy face momentum.

The fixture-only seed table contains `catchment volume_m3 discharge_m3_s`, with
full-precision numeric serialization and one record for every input-order
catchment. Prescribed land exchange has an explicit per-case schema for runoff
in m3/s and throughfall, potential open-water ET and infiltration in mm per
outer interval. These test-driver assets do not add model runtime input formats.

## Two validation layers

The required routing acceptance fixture calls the production
`prepare_routing`/`advance_river_system` path from a test driver. It loads the
real network, seed and new production input adapters, and supplies explicit land
exchange. Begin with documented zero exchange, then controlled runoff/rain/ET
sources for budget checks. The fixture does not execute the defective land
initialization or fabricate terrestrial HRUs. Externally prescribed exchange
remains part of the case identity.

The full coupled RS adapter/run remains a separate diagnostic using the original
HRUs and forcing. Its checked failure at catchment 738 is retained as a failure,
with references to #30–#32. It is not promoted to a passing regional regression
or hidden behind relaxed tolerances. Full coupled acceptance follows resolution
of those issues and an agreed initialization treatment.

| Routing case | Purpose | Qualification |
| --- | --- | --- |
| Natural | Network/state control and numerical budget | Prescribed land exchange |
| Discharge | All 22 valid ONS series | Add labelled zero/shortage/reversal controls |
| Stage | Explicit outlet stage and reverse-flow response | Constant RS datum reference plus controlled variation; no rating law |
| Wind | Sparse directional stress with common speed | Zero/reverse/quarter-turn controls and observable response |
| Open connections | All mapped non-self source faces | Current momentum/donor formulation differs from RS |
| Overbank connections | Donor bankfull and sill switching | Explicitly controlled mode/sill scenario |
| Combined | All four capacities and competing transfers | Common valid window; controlled boundary/connection choices |

The RS saved trajectories provide a comparison report, not cross-model acceptance
thresholds. Their land exchange, active features, outlet law and stage treatment
differ. Keep the saved comparison, the new seed and reviewed core expectations
distinct in metadata and plots.

## Regression harness, artifacts and reports

Add a dedicated routing-fixture executable and runner, rather than a new runtime
switch in the model. Reuse production diagnostic I/O and the integrity resolver.
The resolver currently allowlists Magdalena roots; add narrowly scoped RS roots
and a separate metadata file/archive without replacing the existing release.
Test exact inventories, checksums, missing files, traversal and link rejection.

Extend the comparator with float64 and per-product entity metadata. Defaults
remain catchment products; lateral products specify connection count and an ID
map. Reports use connection IDs/endpoints instead of labelling them catchments.
Verify output maps before comparing values. Preserve the existing absolute and
relative acceptance semantics and existing fixture tolerances.

The driver also writes real64 river volume and state records needed for an
independent per-catchment budget audit. Provide interactive HTML comparing cases,
legacy trajectories, Q, stage, storage, directional transfers and residuals.
Report first divergence, bias/RMSE, cumulative transfer, dry-flow relative-error
floor and seed differences. Reuse existing report code where dimensions fit.

Keep large inputs/results outside Git. Build a checksummed local bundle first;
record raw-source hashes, conversion version, source/target commits, compiler,
flags, interval support, mappings, assumptions and every controlled perturbation.
Freeze reviewed expectations into a separately pinned immutable asset before
claiming clean-checkout download support. Benchmark size/runtime before adding a
`workflow_dispatch` regional job using the same runner and report artifacts.
Small synthetic contracts remain in normal CI; the RS workload starts manual-only.
The independent report-workflow PR #29 retains its existing scope.

## Acceptance and implementation sequence

1. Implement diagnostics/reset ownership and MC/inertial accumulation. Prove
   per-face directional totals, confluence addition, interval reset, zero and
   curtailed transfer, stage inflow and multi-substep reversal independently.
2. Implement output flags, mappings, float64 files and lifecycle. Toggle outputs
   on/off and repeatedly pack/write records while asserting identical physical
   trajectories and identical diagnostics. Parse actual files and check shape,
   units, ordering and zero-connection behavior.
3. Implement the converter, seed audit and routing driver on a short interval.
   Verify the compiled lookup and prescribed land exchange. Keep rejected source
   records and assumptions in the manifest; preserve all ordinary channels.
4. Add the seven 48-hour cases and the separate coupled diagnostic. Verify
   finite/nonnegative storage, per-catchment continuity, domain closure and equal
   debit/credit of internal channel/lateral transfers using the accepted integrals.
   Check each feature has an observable effect and required gates/reversals fire.
5. Extend fixture resolution/comparison/reporting, repeat with GNU Release,
   trapped GNU Debug and Intel, and establish reviewed core references. Do not
   fit tolerances to unexplained differences or overwrite the RS comparison.
6. Run both Magdalena regressions, architecture, formatting and strict MkDocs.
   Existing output products must retain the preceding corrected trajectories.
   Record the known MC reference mismatch separately from new-fixture acceptance.
7. Freeze the distributable artifact, add the manual regional workflow after
   size/runtime verification, and update PR #28 with the actual coverage and
   remaining full-model limitations.

Whole-model restart assessment stays separate: inventory every evolving state
and precision loss, define checkpoint time/forcing alignment, and establish
uninterrupted-versus-resumed tests for land, ET and each routing method before
choosing a format change. New interval flux diagnostics do not expand that state.
