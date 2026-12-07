# Legacy migration reference

This reference maps the flat Fortran source tree and runtime interface before
the architecture refactor to the current modules and names. It helps readers
follow older code notes, papers, local patches, and model datasets.

## Absolute parameter inputs

The model consumes supplied vegetation resistance, WC, and Kinf directly.
The former resistance multiplier of 1.5, WC ceiling of 0.1, and replacement
of Kinf with `min(Kint,20)` have been removed. Input values now express the
intended physical parameters. Existing parameter files and regression
references require review and updates for this input contract.

Optional model settings retain the former scientific coefficients and
state-dependent controls, including canopy storage's timestep factor. The
[I/O reference](../architecture/io-reference.md#configuration) lists their
defaults and bounds. Hotstart soil storage retains precedence over the initial
soil-water fraction.

## Reference versions

| Reference | Revision | Meaning |
| --- | --- | --- |
| Legacy source and runtime baseline | [`41146b1`](https://github.com/HGE-IPH/MGB-model/commit/41146b1) | Parent of the architecture refactor in #11; the source tree contains 43 flat Fortran files. |
| Architecture refactor | [`a14415a`](https://github.com/HGE-IPH/MGB-model/commit/a14415a) | Refactor commit for #11. |
| River-extension comparison base | [`23f1a39`](https://github.com/hge-iph/mgb-core/commit/23f1a395d2c2c97baab744d8af814a53dedfdffe) | Upstream modularity PR #26, before the river extensions. |
| Current implementation | [`feature/river-extensions`](https://github.com/hge-iph/mgb-core/tree/feature/river-extensions) | Source paths, routines, and variables described by these tables. |

The source comparison uses the parent of #11 as its baseline. The runtime
comparison uses that revision's readers, writers, namelists, and regression
fixtures.

## River boundary and substitution migration

The ordinary local-inertial outlet in upstream PR #26 already used
`downstream_boundary_slope`. A converted slope above $10^{-12}$ m/m projected
the outlet bed and water surface downstream; values at or below that cutoff,
including zero,
supplied a fixed external head at bankfull elevation. The current executable
retains this default when `boundaries_enabled=0` and adds independent
per-outlet stage, signed discharge and fallback definitions. A fixed external
head leaves the modeled cell's water level free to evolve.

The retired reservoir process had different responsibilities. It marked a
reservoir catchment and its direct upstream links as special `-2` boundaries
with a fixed 0.1 m/km fall. Reservoir inputs could replace lake
stage-area-volume tables with constant-area geometry. Available release
observations replaced routed discharge, interpolating from the previous outer
discharge to the prescribed value. A separate post-continuity operation capped
storage at bankfull after activation. These operations were specific to the
reservoir route, rather than generic downstream stage/discharge inputs.

The current implementation retains the supplied channel/floodplain geometry
and ordinary prepared river connectivity. Local discharge observations enter
`assimilation.txt` and estimate artificial lateral water through feedback.
They keep the land calculation active at the observed catchment and do not
replace its outgoing discharge or cap its storage. A known exchange at the
edge of the model instead belongs in `boundaries.txt`, which supports inertial
outlets. These two inputs express different physical assumptions.

Upstream also contained general Muskingum-Cunge discharge-substitution code.
Its standard namelist reader exposed no site-count or site-map configuration
for that path. The supported current observation interface is local discharge
assimilation in both methods; it supplies feedback rather than exact
hydrograph replacement. Ordinary Muskingum-Cunge inflow remains assembled from
the river network and terrestrial flow. The method has no downstream hydraulic
input in the current runtime interface.

The keys `reservoir_method`, `reservoir_substitution_enabled` and
`reservoir_count` are retired and produce an explicit migration error, including
old disabled values. A run with reservoir substitution disabled removes those
keys and leaves the new extension switches at zero. A run that previously used
the reservoir process requires a review of observations, outlet conditions,
geometry and topology; feedback is a deliberate scientific change.

Earlier revisions of this feature branch combined local prescriptions and
downstream conditions in one boundary table. The current files separate
hydraulics from assimilation. The
[migration tool](https://github.com/hge-iph/mgb-core/blob/feature/river-extensions/scripts/migrate_river_inputs.py)
previews that split and applies it with `--apply`. Its scope is the mixed table;
it does not reproduce the retired reservoir geometry or storage-cap process.
The [I/O reference](../architecture/io-reference.md) defines the current
records, and the [routing capability table](../model/river-routing.md#river-observations-and-external-forcing)
defines support by method.

## How to use the tables

The tables record correspondence for reading and migration work. “Split” means one legacy file or variable now has owners in more than one module. “Consolidated” means multiple legacy routines or files now share one current owner. “Removed” means the old interface or calculation has no current counterpart. An item marked “absorbed” remains part of a larger current procedure but no longer has a separate entry point.

The [shared-variable mapping](shared-variables.md) lists former globals by
their current module. The [routine-local mapping](routine-locals.md) lists
selected former globals now used as local equation inputs or temporaries.

For current implementation, see:

- [Architecture overview](../architecture/architecture.md)
- [Components and dependencies](../architecture/components-and-dependencies.md)
- [Execution and data flow](../architecture/execution-and-data-flow.md)
- [I/O reference](../architecture/io-reference.md)

## Terminology

| Historical term | Current term | Usage |
| --- | --- | --- |
| URH | HRU | Historical abbreviation for *unidade de resposta hidrológica*; current English term is hydrological response unit. |
| minibacia | catchment | Local contributing area associated with one explicit river segment. |
| montante | upstream | Direction toward the headwaters. |
| jusante | downstream | Direction toward the outlet. |
| cota | stage or elevation | Water-surface or floodplain elevation, depending on context. |
| cota-área-volume | stage-area-volume | Floodplain lookup relation used by local-inertial routing. |
| vazão | discharge or flow | Volumetric flow rate; identify the variable context and units. |
| solo | soil | Soil storage and flux domain in catchment water balance. |

The current model's spatial units and storage concepts are introduced in
[Model concepts](../model/model-concepts.md).
