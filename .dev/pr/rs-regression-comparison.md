# RS regression candidate

The July 1, 2025 experiment covers all 8,649 catchments at hourly resolution. The candidate starts at 06:00 from a converted legacy checkpoint and advances six intervals. The core configuration prescribes 20 m at all nine external outlets and 100 m³/s at Garibaldi. The staged legacy rating-curve parameter file contains its header only. This disables the optional stage and volume adjustment while retaining prescribed discharge.

The stock legacy executable also applies a separate discharge law at Rio Grande (8529). It gives zero outgoing flow there throughout this window. A diagnostic copy of the legacy executable bypasses this outlet override to compare the two models under the same prescribed stage. Its restart switch resumes immediately after the saved hour. The lateral-face comparison uses the stock executable with the supplied and empty face tables.

| Experiment | Discharge | Water-surface elevation |
| --- | ---: | ---: |
| Common hot start, 20 m external stage, p99 absolute difference | 2.666 m³/s | 0.007524 m |
| Same experiment, maximum absolute difference | 776.73 m³/s at 8647 | 1.726 m at 8337 |
| Stock legacy with faces vs core, cold start, p99 absolute difference | 1,286 m³/s | 9.281 m |
| Core restart vs uninterrupted core, maximum absolute difference | 0.00000763 m³/s | 0.0000153 m |
| Stock legacy lateral faces on vs off, maximum absolute difference | 145.34 m³/s | 1.049 m |

Core and legacy produce peak wind-induced flow changes of 3,676.76 and 3,676.88 m³/s at catchment 8509 in the same hour. Both use a controlled 6 m/s wind because the opening source records contain missing values. Legacy includes lateral flow through its face network. Core currently has no active lateral exchange calculation. The legacy sensitivity quantifies the impact of this coverage gap.

The shared-state conversion derives wetted area from saved volume using core’s channel-inclusive stage–area table. Legacy records a floodplain-only area below bankfull. At the prescribed Garibaldi release, core caps storage at bankfull and ends at 703.0 m. Legacy ends at 704.726 m with rating curves disabled. Both models deliver 100 m³/s. The largest remaining flow difference occurs at 8647 at 07:00.

The runtime files are local to this worktree under `runs/rs-comparison/`. The standalone HTML report includes paired time series, residuals, percentile differences, maximum locations and run conditions. The local candidate archive contains all inputs, the hot start, a SHA-256 inventory and frozen core outputs. Its verifier uses the existing Python regression harness and checks the hourly boundary volumes. The acceptance check is exact reproduction on the tested GNU Release build. Cross-model discrepancies are reported separately.

```bash
python runs/rs-comparison/reproduce.py
python runs/rs-comparison/rs_inertial/verify.py . build/gfortran/mgb_model
```

The reproduction script uses this workspace’s adjacent legacy checkout and parent Pixi toolchain. The packaged verifier accepts the core repository and executable as arguments. The local case has no CTest registration or published fixture release.

Compared revisions were core `e5684d739db5c253531f2816cbaa4f47d2b720ae` and legacy `cd22d7017f3850538ae7c9551c6a8fe343d49252` on Ubuntu 26.04.1 x86-64 with GNU Fortran 13.3.0.

## Thirty-day wind and substitution comparison

The larger experiment covers February 20 through March 21, 2026 on the same 8,649 catchments. The regular QSUBST file supplies no valid releases. The bundled ONS alternative supplies all 15,840 hourly discharges at 22 sites. The wind file supplies all directions and 610 of 720 hourly speeds. Time interpolation fills 110 speeds in 44 gaps of up to eight hours. Forcing alignment follows the legacy hourly record index.

All runs use 20 m at the nine external outlets and disable lateral faces and tabulated rating curves. The diagnostic legacy driver bypasses the separate Rio Grande outlet override and applies the same wind forcing to land ET as core. Wind-off runs disable the river stress term alone.

The matched cold state uses the configured RS soil fraction of 0.40 and reference discharge of 0.03 times upstream area. A local initializer applies the RS 20 m minimum initial stage and interpolates volume, then writes the state before the first timestep. The production executable reads that unevolved state. Four additional controls exercise the native core cold initializer with the same namelist parameters. Every warm scenario starts from the same legacy checkpoint after the preceding seven days of spin-up with wind and free discharge.

| Scenario | Cold p99 discharge / stage difference | Warm p99 discharge / stage difference |
| --- | ---: | ---: |
| Neither | 83.1 m³/s / 0.132 m | 100.1 m³/s / 0.156 m |
| Wind | 81.6 m³/s / 0.132 m | 97.2 m³/s / 0.156 m |
| Prescribed discharges | 63.4 m³/s / 0.128 m | 77.8 m³/s / 0.149 m |
| Both | 62.3 m³/s / 0.128 m | 74.6 m³/s / 0.149 m |

Each percentile summarizes absolute differences over 6,227,280 catchment-hours. With both features active, matching cold hydraulic initialization reduced the first-day p99 stage difference from 8.67 m to 0.0184 m. Across the 317 wind cells in the warm run with prescriptions, the p99 wind-induced stage change was 0.1833 m in core and 0.1829 m in legacy. The p99 difference between their paired responses was 0.00835 m.

Core delivered the integrated target at every prescribed site-hour within 1.7 × 10⁻⁷ m³. Legacy uses the substep endpoint discharge, while core integrates the same linear series over each substep. Internal levels have a separate storage dependence. A diagnostic that removed only the core bankfull cap reduced the maximum level difference across the 22 prescription sites from 24.38 to 4.80 m cold and from 27.22 to 5.96 m warm.

The standalone report, CSVs, staged cases, logs and reproduction scripts are in `runs/rs-month/`. The scripts run in order with the workspace Python environment.

```bash
python runs/rs-month/matrix.py
python runs/rs-month/cold_seed.py
python runs/rs-month/check_storage.py
python runs/rs-month/report.py
```

## Routing water balance in the thirty-day comparison

Substep instrumentation measured the continuity prediction, zero-storage correction, bankfull removal, outlet export, land runoff, vertical exchange and change in channel storage. The 16 matched simulations and two uncapped diagnostics reproduced the original discharge and level arrays exactly. Each monthly domain budget closed to within 0.001 m³ after including the storage corrections. These results use the staged header-only rating-curve file.

| Model and start with wind and releases | Zero-storage gain / bankfull removal (km³) | Net addition (km³) |
| --- | ---: | ---: |
| Core warm | 2.761 / 0.831 | 1.930 |
| Legacy warm | 2.434 / 0.000 | 2.434 |
| Core cold | 2.800 / 0.703 | 2.096 |
| Legacy cold | 2.574 / 0.000 | 2.574 |

The 22 prescriptions are internal transfers. A release subtracts from its donor cell and adds to its downstream neighbor. Clipping an overdrawn donor at zero creates the missing water. The upper cap discards storage above bankfull at core's prescribed sites. All zero-storage gains occurred at the 22 prescribed cells. All simulations with free discharge had zero corrections. Relative to their wind-only warm controls, core and legacy exported an additional 0.728 and 0.620 km³ respectively and ended with an additional 1.202 and 1.815 km³ in river storage. Small changes in runoff and vertical flux account for the remainder.

At Foz do Chapecó during the hour ending March 10 at 02:00, the prescribed ramp fell from 5,416 to 411 m³/s. Core's last-substep mean of 487.232 m³/s transfers its exact share of the linear ramp. Legacy's last-substep endpoint is 411 m³/s. Core transferred 10,488,600 m³ over the hour and legacy transferred about 10,197,968 m³ using right-endpoint quadrature. Over the full warm combined run, the signed legacy quadrature error across the 22 sites was −0.378 million m³, with 18.627 million m³ of absolute site-hour integration differences.

The wind acceleration has the same sign, squared-speed dependence and bearing projection in both implementations. Using legacy angle and coefficient arithmetic inside core in the warm combined case changed monthly hourly results by at most 0.371 m³/s and 0.000477 m anywhere in the domain. The monthly wind-induced level change on wind cells was about 0.183 m at p99, whereas the inter-model discrepancy in that response was 0.00835 m at p99.

The substep budgets, per-site totals, paired differences, integration checks, wind sensitivity and standalone report are in `runs/rs-budget/`. The runnable scripts are `audit.py`, `wind_check.py` and `summarize.py`.
