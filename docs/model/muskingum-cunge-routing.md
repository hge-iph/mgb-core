# Muskingum-Cunge routing

Muskingum-Cunge is the hydrological routing option used when `routing_mode=0`.
It propagates terrestrial inflow through a sequence of river subreaches. The
[River routing overview](river-routing.md) describes the common network context
and reference discharge used by both routing methods.

For one routing reach, downstream discharge at routing substep $n+1$ is

$$
Q_{out}^{n+1}=C_1Q_{in}^{n}+C_2Q_{in}^{n+1}+C_3Q_{out}^{n}.
$$

For reach travel time $K$, weighting parameter $X$, and routing timestep
$\Delta t_r$, the coefficients are

$$
C_1=\frac{2KX+\Delta t_r}{2K(1-X)+\Delta t_r},
$$

$$
C_2=\frac{\Delta t_r-2KX}{2K(1-X)+\Delta t_r},
$$

$$
C_3=\frac{2K(1-X)-\Delta t_r}{2K(1-X)+\Delta t_r}.
$$

The upstream boundary is interpolated between the preceding and current
catchment inflows over the substeps. Open-water evaporation associated with a
water HRU is bounded by available trace inflow and removed there. Material negative discharge is a numerical error.

## Celerity and reach parameters

For channel slope $S_0$ in metres per metre, Manning roughness $n$, width $B$
in metres, and reference discharge $Q_0$, the current kinematic celerity is

$$
c_0=\frac{1.67S_0^{0.3}}{n^{0.6}}
\left(\frac{Q_0}{B}\right)^{0.4}.
$$

Each meteorological timestep is divided into `muskingum_substep_count`
routing substeps, $N_r$ (default 24):

$$
\Delta t_r=\frac{\Delta t_{model}}{N_r}.
$$

The derived routing timestep uses `real64` in coefficient preparation,
volume integration, and restart configuration. This preserves their shared
duration when the configured count does not divide the model timestep exactly.


The default gives hourly routing for a daily model timestep. The same
configured count controls routing endpoints and the discretization below.

The target subreach length is

$$
\Delta x_{ideal}=\frac{c_0\Delta t_r}{2}
\left[1+\sqrt{1+\frac{1.5(Q_0/B)}{c_0^2S_0\Delta t_r}}\right].
$$

For total catchment river length $L$, the number of subreaches is the nearest
integer to $L/\Delta x_{ideal}$, with a minimum of one. The actual length is
$\Delta x=L/N$, subject to the compiled maximum reach count. This nearest-
integer rule and the compiled maximum reach count are applied by the
executable.

The initial reach parameters are

$$
K=\frac{\Delta x}{c_0},
\qquad
X=\frac{1}{2}\left(1-\frac{Q_0}{BS_0c_0\Delta x}\right).
$$

The executable enforces $0.2\leq X\leq0.5$. When $X<0.2$, it sets $X=0.2$
and replaces the travel time with

$$
K=\frac{\Delta t_r}{3.125X^{1.25}}.
$$

When $X\geq0.5$, it sets $X=0.5$ and $K=\Delta t_r$. Catchments whose network
order does not exceed one are not subdivided and pass their accumulated flow directly downstream.

After those rules, K is constrained to

$$
\frac{\Delta t_r}{2(1-X)}\le K\le\frac{\Delta t_r}{2X}.
$$

This makes all three coefficients nonnegative and preserves their unit sum. Adjusting K changes the effective travel time relative to the unbounded estimate.

## Initial state

Muskingum-Cunge reach states are initialized from the terrestrial baseflow
propagated through the network. Component water stores are seeded from
$K N Q$ for a uniform steady profile with N reaches. Initial component proportions
include upstream and local runoff. Prescribed requests start with the first advanced
interval and do not supply extra cold-start water. A requested hotstart replaces this
state using the required exact MC companion described in the [I/O reference](../architecture/io-reference.md#hotstarts).

## Conservative storage and discontinuous forcing

Each natural reach stores $S=K[X Q_{in}+(1-X)Q_{out}]$. Segment inflow is the
trapezoidal integral of its left/right traces L and R. If the prior stored upstream
node U differs from L, the first-reach recurrence includes

$$
\Delta Q=\frac{2KX(U-L)}{2K(1-X)+\Delta t_r}.
$$

This term preserves the storage equation when an interval mean or bounded evaporation
changes at a segment boundary. It vanishes for a continuous trace. The final upstream
node stores the actual bounded trace after evaporation. Raw endpoint history would
reintroduce water removed by that loss at the next outer interval.

Natural component stores add assigned input after bounded evaporation and debit the
trapezoidal output volume. Their total is checked against the reach storage equation
each segment. A reconciliation is allowed only within
`128*epsilon*max(1 m3, pre-transfer component magnitude, assigned inflow m3)`.
Signed, absolute and maximum reconciliations and cumulative face-transfer volume are
reported in the model log. Material discrepancies stop the run.

[Prescribed boundaries](river-boundaries.md#muskingum-cunge-transfer-contract) use
accepted exact segment volumes as the component-store budget. Their endpoint/reach
histories describe flow and never debit the store a second time.
