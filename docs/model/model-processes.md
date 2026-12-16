# Model processes and numerical assumptions

This page records the assumptions that remain visible when the legacy
implementation changes. It describes the current executable order and
invariants. The equations and conceptual background are in [Model concepts and
discretization](model-concepts.md), [energy and evapotranspiration](energy-balance.md),
[soil and catchment processes](soil-and-catchment-processes.md), the
[river-routing overview](river-routing.md), and
[parameters and initial state](parameters-and-initial-state.md).

Readers of pre-refactor papers or code notes can use the
[legacy routine and flow mapping](../migration/routines-and-flow.md) and
[shared-variable mapping](../migration/shared-variables.md) and
[routine-local mapping](../migration/routine-locals.md) to translate
historical identifiers into current modules and routines.

## Timestep order

For each meteorological timestep, MGB follows this order:

1. The configured hotstart state is optionally written.
2. Precipitation and the selected meteorological forcing series are read.
3. Evapotranspiration is calculated and runoff is updated for every HRU within
   the vertical water-balance loop.
4. The river network is routed with Muskingum-Cunge when that mode is active.
5. Lateral groundwater, subsurface, and surface inflows are assembled.
6. Local-inertial routing, including floodplain continuity, is advanced when
   inertial catchments are present. The completed inertial discharge is rounded
   into outer-step history for the next interval.
7. One output value per catchment is stored for each enabled output stream.
8. The calendar and Julian date advance.

The order is part of the numerical behavior. In particular, the `update_catchment`
routine calculates evapotranspiration for each HRU before updating that HRU's
soil storage and generated flow. The current timestep forcing is used by this
vertical balance before lateral inflow is handed to routing.

## Vertical water balance

Each catchment is partitioned into HRUs. HRU percentages are area fractions and
must sum to 100 percent for every catchment. Precipitation is converted into
the catchment/HRU balance, with the flooded area removed from the effective
terrestrial area when inertial flood routing is active.

The soil storage uses the ARNO infiltration relationship. The current
implementation limits infiltration by available storage and precipitation,
produces surface runoff when the soil cannot accept the water, and routes
subsurface and groundwater contributions through linear reservoirs. State
updates include:

- soil water storage;
- interception storage;
- surface, subsurface, and groundwater reservoir storage;
- capillary transfer from groundwater to soil; and
- surface, subsurface, and groundwater fluxes.

The executable uses the groundwater threshold for both groundwater and
subsurface drainage. With inertial routing, floodplain infiltration uses
the supplied `Kinf` rate in mm/day with the current flooded-area and
soil-saturation factors.

Depth variables are generally in millimetres over the catchment or HRU.
Discharge variables are in cubic metres per second. Reservoir volumes used by
the flood solver are cubic metres. Conversions between depth, area, and
discharge are retained in the source and must not be moved across the timestep
boundary without a regression justification.

## Evapotranspiration

The evapotranspiration routine computes evaporative demand from radiation,
temperature, humidity, pressure, wind, vegetation, and surface parameters. It
separates:

- evaporation from canopy interception;
- soil and vegetation evapotranspiration;
- evaporation from open flood waters;
- evaporation from water HRUs; and
- potential open-water evaporation.

Available interception storage limits actual interception evaporation. Soil and
vegetation demand is limited by soil moisture thresholds and available water.
The unstressed threshold is configured by `unrestricted_et_soil_water_fraction`,
with a default of 80 percent of maximum soil storage.
Open-water demand is applied to the water surface and is also included in the
floodplain continuity adjustment. Reported evapotranspiration outputs are
depths per model timestep unless explicitly identified as potential demand.

## Radiation and meteorological forcing

The forcing reader always reads one precipitation record per model timestep.
Temperature, radiation, humidity, wind, and pressure can independently use
direct-access time series or monthly climatology according to the forcing
flags. Monthly radiation option selects the stored radiation interpretation:
sunshine hours, sunshine percentage, or radiation.

Net radiation combines shortwave and longwave terms using the configured
albedo, day-of-year geometry, humidity and temperature. The source
constants and precision define this implementation, including its units and
radiation method.

## River routing

Routing mode zero uses Muskingum-Cunge reaches. Catchment parameters determine
reach count, celerity, wave travel time, channel geometry, and routing
coefficients. The implementation preserves the legacy reach subdivision limit
and its upstream/downstream boundary ordering. The complete formulation is in
[Muskingum-Cunge routing](muskingum-cunge-routing.md).

Routing mode one uses the local inertial solver. It selects a stable internal
timestep from the current water depth and reach length of every enabled
catchment, together with the configured Courant alpha and gravity. The
downstream boundary slope is supplied in metres per kilometre and converted to
metres per metre by multiplying by 0.001 before it is used. The configured
thread count controls the existing OpenMP parallel regions. The complete
formulation is in [Local-inertial routing](local-inertial-routing.md).

## Floodplain continuity

For an inertial catchment, water volume is advanced from the previous volume by
the internal timestep. The balance includes upstream discharge, local
catchment lateral inflow, outgoing channel discharge, precipitation,
floodplain infiltration, and open-water evaporation. With `lateral_connections_enabled=1`, signed [lateral transfers](lateral-connections.md) enter the balances of the two connected catchments with opposite signs. At an outlet, a [downstream hydraulic condition](river-boundaries.md) determines external exchange.

Continuity applies any [local observation correction](river-assimilation.md)
before updating stage, depth and flooded area. Optional
[wind stress](wind-stress.md) enters momentum on each inertial substep.

## Stage-area extrapolation

The floodplain tables contain a bottom elevation and elevation/area points.
The runtime builds stage, area, and cumulative volume tables for each
catchment. Between table points, stage and area are linearly interpolated in
volume space.

When volume exceeds the upper table bound, the implementation holds the last
available flooded area constant and increases stage by the excess volume divided
by that area. This is intentional behavior for the available topographic
table, including reservoir-like water bodies. A minimum positive water depth
is retained when a flooded catchment is nearly dry.

## Numerical invariants

The migration preserves:

- source execution order and branching;
- single- versus double-precision declarations;
- direct-access record lengths and record ordering;
- date formatting used in hotstart names;
- HRU and catchment row ordering;
- binary payloads and text numerical fields; and
- the executable name, mgb_model.

The new names are a deliberate interface break. They do not imply conversion
of old datasets or automatic discovery of historical aliases.
