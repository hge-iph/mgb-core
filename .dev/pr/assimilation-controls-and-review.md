# Assimilation controls and PR review

Historical review before the input separation. The current implementation and
validation are recorded in [river-boundary-assimilation-separation.md](river-boundary-assimilation-separation.md).

## Implemented behavior

Local assimilation defaults to `tau = assimilation_timescale_fraction * model_timestep`.
The fraction defaults to 0.2; an hourly model therefore uses 720 seconds. An
explicit positive site timescale in `boundaries.txt` takes precedence.
Discharge proportional gain defaults to 4 and remains independently overridable.

`assimilation_min_consecutive_observations` defaults to 3. A local instantaneous
observation updates the existing correction only after that many samples spaced
by the outer model timestep. Missing samples reset the sequence. Incomplete
windows preserve the held flow and PI residual. Zero counts as a valid sample.
The counter advances once per outer step, including when routing uses many
substeps. A threshold of 1 permits every available observation.

Interpolated targets remain continuous and bypass the instantaneous gate.
Hydraulic outlet conditions retain their direct availability/fallback logic.
The new controls affect local assimilation; changed local storage can naturally
affect downstream hydraulics. No moving average or observation-time advance is
part of this implementation.

The versioned assimilation companion preserves flow, PI residual, count and
absolute last-sample time. This maintains the sequence when a restarted file
contains only new observations. Older companions restore their flow/error and
start with an empty window; supplied pre-start samples can reconstruct it.
Binary runoff and inertial restart layouts are unchanged.

## Validation

Validation uses Linux x64, GNU Fortran 13.3, the Release build under
`build/gfortran`, and the existing CTest registrations. No new suites were added.

- CMake build and 31 model-settings checks pass. Architecture, process,
  river-coupling, output-independence and regression-harness checks pass.
- Magdalena Muskingum passes. The inherited Magdalena inertial v2 reference
  still exceeds tolerances following the junction-width fix; its reference and
  tolerances remain unchanged.
- The standalone RS verifier passes on the available 8,649-catchment input
  bundle. The pinned reference runs with its explicitly recorded earlier
  controller settings. New cases exercise the current default window and
  response fraction, restart across a valid sequence without pre-start rows,
  subsequent held flow and immediate downstream forcing.
- A paired 888-hour Taquari run compares the new production gate with an
  independently masked input series in the preceding held-correction binary.
  Both use a 720 s response and identical initial state/weather. Discharge,
  level at every saved site and the local water ledger match exactly.
- Source format, strict MkDocs and whitespace checks pass. Logs and disposable
  evidence are under `runs/pr-settings-review/`.

The current patch was not revalidated with Intel ifx or Windows: those compiler
environments are unavailable in this session. This statement concerns this patch
and does not change the repository's documented validated platforms.

## Three-agent review

Three read-only Terra high reviews examined assimilation/restart behavior,
hydraulic boundaries/wind/lateral transfers, and architectural separation.
The review caught two adaptations needed in the maintained RS verifier: its
record-order test now keeps the version header first, and its reference control
states the earlier observation threshold explicitly. Both were addressed.
The reviewers identified no additional confirmed production defect in the
reviewed gate and hydraulic dispatch paths.

Open review gaps, in priority order:

1. The branch conflicts with the current `refactor/modularity` base in five
   documentation files: `components-and-dependencies.md`,
   `execution-and-data-flow.md`, `io-reference.md`, `extending-processes.md`,
   and `testing.md`. A read-only `git merge-tree` check confirms the conflicts.
   This settings change leaves reconciliation as a separate review step.
2. PR 28's published description describes retired architecture, controller
   behavior and test counts. It needs rewriting around the current flat state
   modules, local assimilation, distinct hydraulic conditions and eight inherited
   CTest registrations before merge.
3. The enabled-feature RS regression depends on a prepared external bundle.
   A clean checkout and ordinary CI exercise Magdalena with the optional river
   features disabled. Local RS evidence is available, but equivalent portable
   fixture distribution and enabled-feature CI remain open.
4. Current-patch Intel/Windows validation remains pending. Short deterministic
   contracts and the RS case establish implementation behavior, rather than
   universal observation skill for the chosen global defaults.
5. Holding a correction through a long sparse period can add or remove substantial
   water. This is the explicitly selected behavior. Station datum, data quality,
   response time and the water ledger remain relevant to scientific acceptance.

The older `.dev/pr/rs-downstream-comparison.md` is marked as historical because
its correction limits and other controls predate the present implementation.

## Boundary and assimilation separation diagnosis

The physical roles are distinct:

| Responsibility | Current behavior | Shared contract |
| --- | --- | --- |
| Hydraulic outlet | External stage in momentum or signed external discharge; fallback during missing samples | `boundaries.txt`, series bank and globally unique IDs |
| Local assimilation | Feedback-generated artificial water in continuity; held correction during gaps | Same file and IDs, separate catchment map, water ledger and checkpoint memory |

`boundary_is_active` serves sampling for physical forcing. The new
`assimilation_is_active` applies the observation gate only to local observation
indices. `boundary_index_by_catchment` and `outlet_index` already distinguish the
roles and allow one of each at the same catchment. The record role, rather than
whether the cell is a sink, determines the operation.

The remaining mixture is in ownership and naming: `river_prescribed_boundary`
contains both pure series evaluation and a mutable feedback controller;
`boundary_io` loads both roles; `boundaries_enabled` enables both; and the
packed arrays and ID namespace are shared. Local stage correction lives in
inertial routing while both routing methods call the discharge controller.

Recommended next scope is a narrow module/documentation separation within the
current PR: keep generic sampling/integration shared, give local observation
qualification and correction a clearly named assimilation module, and describe
hydraulic forcing separately. Preserve the compatible record format, IDs,
existing enable flag and output/restart names. A new pair of user-facing input
systems or flags would add migration work without resolving a scientific issue.

Splitting the published branch into two independent PRs is possible, but requires
a curated reconstruction. Existing commits combine boundary abstractions,
assimilation, restored outlets and lateral connections. A mechanical cherry-pick
would not produce two validated independent changes. Resolve the base conflicts
and update the current description before deciding to rebuild that stack.
No module, file-format or PR split was implemented in this change.
