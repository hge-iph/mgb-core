# Local river observation assimilation

A gauge measures discharge leaving a catchment or water level within it. MGB uses the discrepancy between the observation and the simulated quantity to estimate a signed lateral flow. The correction adds or withdraws water through continuity. The river solver propagates the hydraulic response through the network. At an outlet, an independent [downstream hydraulic boundary](river-boundaries.md) supplies the external head or exchange.

Relaxation toward observations has a long history in numerical modelling. WRF-Hydro applies a discharge adjustment within Muskingum–Cunge routing, demonstrating how a gauge correction can propagate through a river network. In MGB the adjusted quantity is a local source of water. Its volume is explicit, so a user can assess the water required to sustain a fit. A discharge discrepancy alone cannot identify which upstream input, hydraulic parameter or observation caused it. [Hoke and Anthes (1976)](https://journals.ametsoc.org/view/journals/mwre/104/12/1520-0493_1976_104_1551_tionmb_2_0_co_2.xml) · [WRF-Hydro streamflow nudging](https://wrf-hydro.readthedocs.io/en/readthedocs/nudging.html) · [Pan and Wood (2013)](https://hess.copernicus.org/articles/17/4577/2013/)

## Observation timing

`assimilation_enabled=1` loads one observation type per configured active catchment. Instantaneous observations coincide with outer timestep starts. The default gate requires three consecutive available observations, including the current one. It counts each timestamp once across routing substeps. The count controls availability only. The update uses the current value without averaging the qualifying samples. A zero counts as available, and pre-start records can qualify the first timestep. A missing record, value or `NA` breaks the sequence.

```mermaid
flowchart TD
    A{Sampling mode} -->|Instantaneous| B{Consecutive samples sufficient?}
    A -->|Interpolated| C[Evaluate target over routing substep]
    B -->|Yes| C
    B -->|No| H[Request last retained flow]
    C --> D[Compute discharge or stage correction]
    D --> E[Limit withdrawal to available water]
    H --> F[Limit withdrawal to available water]
    E --> G[Save accepted flow for the next substep]
    F --> I[Keep prior flow estimate and residual]
    G --> J[Apply accepted volume and record water budget]
    I --> J
```

An interpolated series bridges missing records and bypasses the gate. Its valid endpoints cover the entire advanced period. Linear interpolation uses the later sample to reconstruct the intervening target, which suits retrospective analysis. A forecast using observations available at issue time uses instantaneous records through that cutoff. The controller continues requesting its retained flow during gaps and incomplete sequences. A long outage can therefore add or withdraw substantial water. For example, a held addition of 10 m³/s contributes 864,000 m³ in one day.

## Discharge feedback

Let $h$ be the routing substep in seconds and $\tau=f\Delta t_{model}$ the response time common to all sites. The default $f=0.2$ gives 720 seconds for an hourly outer timestep. At an active update the residual $e=\bar Q_o-Q_s$ compares the observed mean flow over the substep with the simulated outgoing discharge. For retained flow $L$ and preceding observed residual $e_{prev}$, the requested lateral flow in m³/s is

$$
L_{req}=L+\min(1,h/\tau)e+K_p(e-e_{prev}).
$$

The first increment accumulates a persistent residual. The proportional term responds to a change in residual. The dimensionless site gain $K_p$ defaults to four for discharge, and zero selects integral-only feedback. A cold controller starts with zero flow and residual. The choice of gain affects tracking and oscillation as storage and discharge respond with different delays. The [published methods](references.md#observation-assimilation-and-numerical-water-accounting) support relaxation, routing of gauge adjustments and feedback under constraints. MGB’s incremental controller, retention of the last flow through gaps, and defaults ($f=0.2$, $K_p=4$, three consecutive observations) are implementation choices. Their suitability requires site-level assessment of tracking error, oscillation and artificial water volume during outages.

Available water bounds the applied withdrawal. During an active update the controller retains the **accepted** volume divided by $h$, which keeps an infeasible withdrawal from accumulating in the flow estimate. This follows the control principle of feeding back achievable action under saturation. During an observation gap the estimate and residual stay fixed even if the actual withdrawal is smaller. Limiting how much a cell can donate follows the mass-budget reasoning used in positivity-preserving wetting and drying schemes. MGB applies that constraint using the water available in its own routing scheme. [Åström and Rundqwist (1989)](https://portal.research.lu.se/en/publications/integrator-windup-and-how-to-avoid-it/) · [Bollermann et al., wetting and drying fronts](https://arxiv.org/abs/1412.3580)

Local-inertial routing compares signed discharge with the current momentum-derived flow and applies the correction to storage after ordinary fluxes and dry-cell handling. The momentum equation retains its hydraulic gradient, friction and existing Froude restriction. Muskingum–Cunge compares nonnegative discharge with the most recent routed outlet flow. It adds the accepted lateral rate at both ends of the reach input interval, with withdrawals bounded by the available endpoint inflows after evaporation. Direct-routing headwaters pass on the corrected inflow in the same substep. Other reaches use their ordinary recurrence.

## Stage and storage

At a local-inertial site, the channel and floodplain geometry maps the observed water-surface elevation at substep start to target storage $V_o$. At or below bed elevation the target is zero. Above the table, storage grows with the last tabulated area. For freely routed storage $V_f$, backward-Euler relaxation of storage toward the target requests

$$
\Delta V=\frac{h}{\tau+h}(V_o-V_f).
$$

The fraction lies between zero and one. For a constant target and zero net physical inflow, every update retains $\tau/(\tau+h)$ of the preceding storage error. When $h=\tau$, two updates remove three quarters of the initial error.

![Analytical curves of remaining storage error over six updates for three substep-to-response-time ratios](../assets/model/assimilation-relaxation.svg)

*Analytical stage-relaxation response for a fixed target and no physical flux. Points are successive applications of the storage equation.*

For a steady net physical inflow $D$, the post-update equilibrium satisfies $V=V_o+\tau D$. Locally, the corresponding level bias is approximately $\tau D/A$, where $A=dV/dH$. The gauge and geometry must share a vertical datum. A datum error $\delta H$ shifts the target volume by approximately $A\delta H$, which can dominate the inferred correction on a wide floodplain. A measured elevation alone does not establish water depth.

## Water budget and restart

`output/assimilation_fluxes.txt` reports requested, accepted and signed unmet volumes per site and outer interval. Accepted volume equals gross addition minus gross withdrawal. These artificial volumes enter the basin balance separately from terrestrial runoff and exchange across the physical boundary.

A timestamped text companion to the binary hotstart preserves retained flow, the preceding discharge residual, the consecutive-sample count and the last checked absolute sample time. Matching uses site ID and catchment. Earlier companions restore the fields they contain. A missing companion starts a cold controller, and supplied pre-start observations can seed the gate. The [I/O reference](../architecture/io-reference.md) defines the inputs, diagnostics and restart records.
