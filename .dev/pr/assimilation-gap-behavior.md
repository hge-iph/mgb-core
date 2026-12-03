# Retained corrections during observation gaps

Discharge and stage observations retain an artificial lateral-flow estimate at each interior site. A missing instantaneous observation freezes that estimate and continuity keeps applying it. Water availability can reduce the actual withdrawal. The held estimate survives that shortage and is updated when an observation returns. Both routing methods account for requested, accepted and unmet water. Restart companions include both observation types.

The optional observation amplitude limit and its automatic derivation from reference discharge and observed maxima are removed. Existing boundary files with that field receive an explicit migration error. The observation timescale remains the existing controller parameter. Downstream hydraulic series continue to use their configured fallback during missing intervals.

## Restrictions in the routing code

| Restriction | Basis and effect | Origin |
| --- | --- | --- |
| Artificial-flow amplitude ceiling | Removed because it had no established numerical or physical basis. | Introduced with assimilation |
| Available-water withdrawal | The accepted volume cannot spend more water than is available. The ledger records the unmet request. | Continuity requirement |
| Shared channel and face donor factor | Competing explicit transfers share a donor's available volume. | Restored lateral solver |
| Courant timestep | Reach and connection length and flow depth determine the explicit routing step. | Inherited routing and restored face solver |
| Main-channel Froude cap | Enforces a subcritical regime through the inherited momentum calculation. This is a modelling assumption, and its impact requires separate scientific validation. | Inherited local-inertial solver |
| Integral gain bound | The existing update uses min(1, dt/tau). This is an update-rule assumption for response times shorter than a routing step. It has no effect when dt/tau is below one. | Existing assimilation controller |
| MC coefficient and nonnegative-flow restrictions | Retain the existing recurrence's admissibility conventions. | Inherited Muskingum–Cunge solver |

## Validation

The existing science and model-setting checks cover persistent discharge and stage corrections, water shortage without lost memory, MC headwaters and reaches, and resumed observation updates. The RS standalone regression includes a restart inside simultaneous discharge and stage gaps. Linux GNU Fortran 13.3 and Intel ifx builds pass these checks. Both full eight-test suites retain the known Magdalena inertial fixture mismatch. The seven disabled-feature Magdalena output streams reproduce the pre-change results byte for byte.

The natural-flow experiments use the production executable at Alegrete, Manoel Viana, Rio Bonito and Maquiné. Cold and warm runs share identical weather and hydraulic boundaries within each pair. Reset comparisons use a diagnostic executable that switches off the correction only at the selected cutoff. This preserves the production history at any genuine earlier observation gaps.
