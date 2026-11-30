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
this numerator. A prescribed discharge boundary sets the outgoing discharge
at its catchment after the momentum calculation. Available donor water limits
accepted transfers on every substep, including zero wind.

$C$ is entered as its actual dimensionless value: `2e-5` represents
$2\times10^{-5}$. A zero coefficient contributes exactly zero momentum and
requires no direction series. An entirely zero-coefficient wind configuration
preserves the same always-on donor-acceptance result as disabled wind.

## Forcing and timing

Wind speed comes directly from the selected core `wind_speed` field, using
either monthly climatology or `wind_speed.bin` under the existing forcing
option. This common input supplies raw 10 m wind speed in m/s. Wind stress
uses that raw value. The same meteorology also affects land evapotranspiration,
whose calculation retains its existing wind transformations and behavior. Active wind stress requires finite,
nonnegative speed.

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
