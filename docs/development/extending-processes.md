# Extending scientific processes

Each catchment process has a public routine that receives the current HRU
values and supplies the selected method with its coefficients and prior state.
A method implements the equations. The process can adapt different internal
state layouts to the same physical exchange.

| Public routine | Current formulation and exchange |
| --- | --- |
| `update_soil_water_balance` | `solve_single_layer` updates one HRU's water store and returns accepted ET, runoff, drainage, capillary rise and floodplain infiltration in mm per outer step. |
| `calculate_et_demand` | `calculate_penman_monteith` returns wet-canopy, open-water and full-energy soil demand in mm per outer step. |
| `route_inertial_flow`, `route_muskingum_cunge_network` | Each river method consumes current lateral contributions in m³/s and advances one outer interval using its own integration schedule. |
| `apply_reservoir_release`, `apply_reservoir_limit` | The prescribed method interpolates discharge in m³/s at a substep endpoint and caps hydraulic storage in m³. |

## Alternative soil method

```mermaid
flowchart LR
    HRU[update_catchment] --> P[update_soil_water_balance]
    P -->|soil_method = 1| M[solve_single_layer]
    P -. Additional selection .-> N[Alternative soil formulation]
    M --> A[Accepted water and fluxes]
    N -. Same exchange .-> A
    A --> HRU
```

A compatible alternative lives beside `catchment/soil/single_layer.f90`.
The selector in `water_balance.f90` supplies that method's inputs. The
existing method indexes storage by catchment and HRU, and coefficients by
subbasin and HRU. It corrects actual ET and the runoff components together
when they exceed available water. Its caller consumes the accepted fluxes.

A method with persistent layer stores defines them in `state`, supplies
initial conditions, and defines how restart files represent those stores.
Its aggregate storage must have a defined meaning for ET stress, saturation
and total-water-storage diagnostics. The process and its consumers document
any changed exchange. Compiled sources are listed in `CMakeLists.txt` and
scientific calls in `SCIENCE_CALLS` in the architecture checker.

## Additional process

The runner owns scientific setup and catchment–river sequencing. A routing
method enters its preparation, initialization and timestep selection there.
Readers supply the input data. Catchment redistribution and active-soil
validation run after loading, while reservoir preparation applies the dam
mapping, topology and hydraulic-table changes.

An additional physical process has an explicit call at the scale and interval
where it exchanges water or energy. For example, a snow formulation that
delivers melt to soil after canopy interception updates its snow store in
the HRU sequence and supplies liquid water before the soil balance. It defines
the area basis and the treatment of snowfall in the canopy balance. A process
that changes a hydraulic boundary within an inertial substep belongs in the
river schedule, where continuity can consume the new discharge immediately.

The [execution diagrams](../architecture/execution-and-data-flow.md) identify
these insertion points. Focused tests exercise storage bounds, balance and
transfer timing. Both Magdalena regressions and paired same-compiler outputs
cover the existing default methods.
