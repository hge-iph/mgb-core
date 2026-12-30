# Wind stress

Optional wind stress adds momentum to the existing
[local-inertial river solver](local-inertial-routing.md). It is enabled by
`wind_stress_enabled=1` with `routing_mode=1`; the default is disabled.

## Momentum source

For wind speed $U$, effective dimensionless stress coefficient $C$, wind
from-direction $\theta$, and downstream river bearing $\beta$, the source is

$$
S_w=-CU^2\cos\left[(\theta-\beta)\frac{\pi}{180}\right].
$$

$U$ is in $\mathrm{m\,s^{-1}}$ and $S_w$ is in
$\mathrm{m^2\,s^{-2}}$. Both angles are measured clockwise from north in
degrees. The meteorological **from** direction identifies where the wind
originates; the river bearing points downstream. Wind from the downstream
bearing therefore drives upstream momentum, while wind from the opposite
bearing drives downstream momentum.

With discharge per unit width $q=Q/B_f$, routing substep $\Delta t_r$, flow
depth $h_f$, and water-surface slope $S_y$, the momentum numerator becomes

$$
N=q^n-g\Delta t_r h_fS_y+\Delta t_rS_w.
$$

The solver applies its existing friction denominator and Froude limiter to
this numerator. The resulting discharge enters continuity and the discharge
assimilation residual at active observation sites.

$C$ is entered as its actual dimensionless value: `2e-5` represents
$2\times10^{-5}$. A zero coefficient contributes exactly zero momentum and
requires no direction series. An entirely zero-coefficient wind configuration
preserves the disabled-wind result.

The coefficient scales the projected momentum source linearly. Doubling
wind speed quadruples the source for a fixed direction and coefficient.
A crosswind gives zero projection in the analytical formula. A useful
coefficient check compares simulated and observed setup and reversal timing
under opposing winds, keeping the speed forcing and downstream head fixed
between coefficient trials. A reversed river bearing reverses the source
sign, so the bearing convention matters before fitting the magnitude.

## Forcing and timing

Wind stress uses the core meteorological `wind_speed` field. With
`use_wind_timeseries=1`, the meteorological reader supplies raw 10 m speed in
m/s from `input/wind_speed.bin`. The same field supplies land
evapotranspiration and river stress. The existing monthly-climatology
selection remains available through `use_wind_timeseries=0`. Active stress
requires finite nonnegative speed. Hydraulic wind inputs provide direction
and spatial coefficients.

The coordinator selects speed and direction at the start of each outer model interval
and holds the resulting source throughout that interval's routing substeps.
Direction uses the latest sample at or before the interval start, with
piecewise-constant values between sample times.

## Spatial mapping and direction files

`input/wind_parameters.txt` lists sparse records with columns `catchment`,
`river_azimuth_deg`, `stress_coefficient`, and `direction_series`. Unlisted
catchments have zero stress. Several catchments can reference the same
`input/wind_direction/<id>.txt` file; only series used by nonzero coefficients
are loaded.

Each direction record contains exactly `year month day hour direction_deg`.
There are no minute or validity columns. Series include closing coverage
through the final advanced model interval. The
[I/O reference](../architecture/io-reference.md) gives the complete input
specification, validation rules, and forcing configuration.

Wind speed and direction are forcing inputs, so hot-start files contain no
wind memory. A resumed run reads the binary speed records beginning at its
restart time and loads direction series covering that time.
