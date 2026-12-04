# RS downstream conditions and lateral connections

Historical experiment: the results below precede removal of correction limits
and the configurable assimilation response fraction and consecutive-observation
gate. They document that revision's behavior rather than validating the current
unrestricted controller defaults.

The comparison covers 720 hourly advances from 20 February 2026 00:00 on the complete RS network. The core experiment uses external stage at nine outlets and lateral discharge assimilation at the 22 ONS stations. RS-legacy uses its original substitution, rating-curve, dry-cell, bankfull and Rio Grande outlet rules from revision `cd22d70`. The staged driver adapts restart and land wind forcing. The original legacy checkout is clean.

The hourly wind input contains 610 measured speeds and 110 interpolated speeds. Each model receives the same precipitation and prescribed land wind. The core cold run loads the unevolved RS-equivalent initial state, and the warm run loads a mapped seven-day RS checkpoint. Both distribute internal face transfers through continuity. RS clears face momentum every substep, while core restores accepted face momentum across timesteps and restarts.

## Monthly and forecast results

The offline report is `runs/reports/rs-hydraulics.html`. It includes 36 selectable stations, all four feature combinations, the faces-off sensitivity, historical gaps and terminal forecasts. The full sample with mapped checkpoint is in `runs/reports/sample-input-rs-hydraulics`. Monthly core observations use interpolated targets. Forecast experiments use instantaneous observations and correction limits derived from pre-evaluation data. The hourly wind fill mask and the input digests accompany the experiment in `runs/rs-hydraulics`.

| Warm monthly result | Core | RS-legacy |
| --- | ---: | ---: |
| Mean Rio Grande cell level, m | 20.005 | 20.351 |
| Artificial flow or curve-reset additions, km³ | 4.905 | 0.257 |
| Artificial flow or curve-reset withdrawals, km³ | 3.843 | 3.705 |
| Dry-floor additions, km³ | 0 | 4.253 |
| Bankfull-cap withdrawals, km³ | 0 | 0 |
| Gross lateral exchange, km³ | 47.283 | 1.895 |

The maximum absolute monthly local closure residual is below 0.00005 m³ across the 8,649 catchments in each model and start. At Foz do Chapecó the warm 24-hour gap leaves instantaneous core discharge 730.59 m³/s above control in the first restored hour and 0.11 m³/s below control 24 hours later. RS immediately restores local discharge, while the downstream cell remains 810.48 m³/s above its control in the first restored hour.

## Reproduction and regression

The investigation scripts reuse the prepared regional forcing, cold checkpoint and diagnostic driver under `runs/rs-month`, `runs/rs-budget`, `runs/rs-comparison` and `runs/assimilation`. With those inputs available, `python runs/rs-hydraulics/reproduce.py /path/to/new-workspace` regenerates the experiments and report on a POSIX filesystem. The fixture verifier and its smaller bundle run independently of the investigation scripts, as described in `docs/development/testing.md`.

Both Linux compilers pass the standalone RS regression. The eight inherited CTest registrations retain the existing Magdalena inertial fixture mismatch. The GNU disabled-feature run reproduces the seven pre-change Magdalena output streams byte for byte. The 720-hour role-less assimilation control reproduces its previous discharge, level and correction ledger byte for byte.
