# Local river observation assimilation

A gauge measures discharge leaving a catchment or water level within it. MGB uses the discrepancy between the observation and the simulated quantity to estimate a signed lateral flow. The correction adds or withdraws water through continuity. The river solver propagates the hydraulic response through the network. At an outlet, an independent [downstream hydraulic boundary](river-boundaries.md) supplies the external head or exchange.

A discharge discrepancy alone cannot identify which upstream input, hydraulic parameter or observation caused it. Assimilation therefore records the artificial water required to sustain the correction. The [method references](references.md#observation-assimilation-and-numerical-water-accounting) describe relaxation, routing of gauge adjustments and feedback under constraints; the specific controller and gap policy below are MGB implementation choices.

## Observation timing and station response

`assimilation_enabled=1` loads `input/assimilation.txt` with four columns:

```text
# series_id catchment_id condition f
release 42 discharge 0.2
tributary 87 discharge 2
level 105 stage 3
```

Each active catchment accepts one condition. A series can serve several catchments, each with its own positive finite dimensionless `f`. The series ID selects `input/assimilation_series/<series_id>.txt`. Records use `year month day hour value`, consistent with the other river time-series inputs. Stage values are water-surface elevations in metres in the model geometry datum. Discharge is in m³/s; Muskingum–Cunge accepts nonnegative discharge, while local-inertial routing accepts signed discharge.

All assimilation observations are instantaneous and align with outer timestep starts. The first valid observation takes effect immediately. Its value remains the target throughout that outer interval's hydraulic substeps. A zero is valid. An omitted record, omitted value or `NA` leaves an observation gap. The model uses no interpolation or consecutive-reading gate for assimilation. Boundary sampling remains separately configurable.

Let $\Delta t$ be the outer model timestep and $h$ the current routing substep, both in seconds. Each station has

$$
\tau=f\Delta t,\qquad w=\frac{h}{\tau+h}.
$$

The same weight controls discharge and level assimilation. A larger `f` spreads the response over more time. The denominator includes the routing substep, as in backward-Euler relaxation. Substeps shorten adaptively in local-inertial routing; Muskingum–Cunge uses its configured routing subdivisions. There is no global assimilation response parameter.

```mermaid
flowchart TD
    A{Observation available for this outer interval?} -->|Yes| B[Compute discharge or storage residual]
    A -->|No| C[Request retained lateral flow]
    B --> D[Apply station response weight]
    D --> E[Limit withdrawal to available water]
    C --> F[Limit withdrawal to available water]
    E --> G[Retain accepted volume divided by substep duration]
    F --> H[Keep prior flow estimate]
    G --> I[Apply accepted volume and record water budget]
    H --> I
```

## Discharge feedback

For observed discharge $Q_o$, current simulated outgoing discharge $Q_s$ and retained lateral rate $L$, the requested rate is

$$
L_{req}=L+w(Q_o-Q_s),\qquad \Delta V_{req}=hL_{req}.
$$

The controller starts with $L=0$. It accumulates discharge residuals without a proportional residual-difference term. Available water bounds the applied withdrawal. During an observed update, the controller retains the **accepted** volume divided by $h$, which prevents an infeasible withdrawal from accumulating in its memory.

Local-inertial routing compares the observation with the current momentum-derived flow and applies the correction to storage after ordinary fluxes and dry-cell handling. Its momentum equation retains the hydraulic gradient, friction and Froude restriction. Muskingum–Cunge compares the observation with the most recent routed outlet flow. It adds the accepted lateral rate at both ends of the reach input interval, with withdrawals bounded by available endpoint inflows after evaporation. Direct-routing headwaters pass on the corrected inflow within the same substep; other reaches use their ordinary recurrence.

## Stage and storage

At a local-inertial site, channel and floodplain geometry maps the observed elevation to target storage $V_o$. At or below bed elevation the target is zero. Above the table, storage grows with the last tabulated area. For freely routed storage $V_f$, the requested correction is

$$
\Delta V_{req}=w(V_o-V_f).
$$

The retained lateral flow becomes the accepted correction divided by $h$. The level and discharge methods share timing, response weighting, withdrawal limits, gap policy and water accounting. Their residuals differ because level observes stored water and discharge observes a flux.

For a fixed target and zero physical inflow, successive storage updates retain $\tau/(\tau+h)$ of the previous error. For a steady net physical inflow $D$, the post-update equilibrium is $V=V_o+\tau D$. Locally the corresponding level bias is approximately $\tau D/A$, where $A=dV/dH$.

![Analytical remaining storage error over six updates](../assets/model/assimilation-relaxation.svg)

The gauge and geometry share a vertical datum. A datum error $\delta H$ shifts target volume by approximately $A\delta H$, potentially producing a large correction on a wide floodplain. A measured gauge stage alone does not establish model water depth.

## Missing observations

During a gap, both methods request the last retained rate: $\Delta V_{req}=hL$. A withdrawal can be reduced by a shortage of water, while the retained estimate stays fixed until the next observation. Returning observations resume the ordinary weighted update immediately.

This policy avoids abruptly removing the inferred lateral source at the observation cutoff. It provides continuity of the correction into a forecast, while its persistence remains a modelling assumption. A held addition of 10 m³/s contributes 864,000 m³ per day. Larger `f` moderates observed updates; it does not limit cumulative water during an extended outage. Station evaluation includes tracking, post-cutoff hydrographs and artificial water volume.

## Water budget and restart

`output/assimilation_fluxes.txt` reports requested, accepted, signed unmet, gross added and gross withdrawn volume per series/catchment pair and outer interval. Accepted volume equals addition minus withdrawal. These volumes enter the balance separately from terrestrial runoff and physical boundary exchange.

The `assimilation_state_<timestamp>.txt` companion begins with `MGB_ASSIMILATION_STATE_V1` and stores `series_id catchment_id condition flow`. Matching uses all three identity fields. A present companion contains every configured site; a missing companion starts with zero retained flow. The [I/O reference](../architecture/io-reference.md) defines the input and checkpoint records.
