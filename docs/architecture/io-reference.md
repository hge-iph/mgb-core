# I/O reference

All paths below are relative to the runtime input or output directory selected
by the executable. The model uses direct-access unformatted records for the
binary files. Record lengths are derived with `INQUIRE(IOLENGTH=...)` so Intel
and GNU compilers retain the established physical record layouts.

Runtime file ownership is centralized: `configuration_io` owns `config.nml`,
`static_input_io` owns static parameter, catchment, and floodplain inputs,
`boundary_io`, `wind_io`, and `connection_io` own the optional river extensions,
`meteorological_io` owns climatology and forcing streams,
`hotstart_io` owns hotstart files and schedules, `log_io` owns the log,
and `output_io` owns model output streams. `boundary_output_io` writes accepted
boundary-volume diagnostics. Scientific modules do not open or close model files.

The [legacy runtime name mapping](../migration/runtime-names.md) lists the
pre-refactor namelist groups, keys, filenames, and their current equivalents.

The model uses lowercase runtime directories relative to the working directory:

- `input/`
- `output/`
- `hotstart/`

The regression harness stages runtime files into a temporary working directory,
so tests are not tied to the repository root.

## Configuration

The only configuration file is config.nml. It contains four namelist
groups.

### model

| Key | Meaning and units |
| --- | --- |
| simulation_start, simulation_end | Calendar strings: YYYY-MM-DD HH:mm |
| model_timestep | Meteorological timestep in seconds |
| et_method | ET method; optional, default 1 for MGB Penman–Monteith |
| soil_method | Soil method; optional, default 1 for the combined MGB soil balance |
| hotstart_read_mode, hotstart_write_mode | Hotstart mode flags |
| first_subbasin, last_subbasin | Inclusive simulated subbasin bounds |
| catchment_count, hru_count, subbasin_count | Entity counts |
| climate_region_count | Number of climate regions |
| initial_soil_water_fraction | Initial soil storage / WM; default 0.15, finite [0,1]. Hotstart soil storage takes precedence. |
| unrestricted_et_soil_water_fraction | Soil storage / WM for unrestricted ET; default 0.80, finite (0.1,1]. The wilting threshold remains 0.1 WM. |
| subsurface_drainage_timescale | Minimum subsurface drainage timescale in days; default 10.0, finite and positive. The daily rate is limited by current soil storage / timescale before timestep conversion. |
| canopy_storage_per_lai | Coefficient in `capacity_mm = coefficient * LAI * (model_timestep/86400.)`; default 0.4, finite and nonnegative. The existing timestep scaling is retained. |

### forcing

| Key | Meaning and units |
| --- | --- |
| use_temperature_timeseries | Selects `air_temperature.bin` for temperature forcing when enabled |
| use_radiation_timeseries | Selects `solar_radiation.bin` for radiation forcing when enabled |
| use_humidity_timeseries | Selects `relative_humidity.bin` for humidity forcing when enabled |
| use_wind_timeseries | Selects `wind_speed.bin` for wind forcing when enabled |
| use_pressure_timeseries | Selects `air_pressure.bin` for pressure forcing when enabled |
| monthly_radiation_option | 0 sunshine hours, 1 sunshine percent, 2 radiation |

### routing

| Key | Meaning and units |
| --- | --- |
| routing_mode | 0 Muskingum-Cunge, 1 local inertial |
| thread_count | OpenMP thread count |
| downstream_boundary_slope | Downstream slope in m/km |
| courant_alpha | CFL stability factor |
| reference_discharge_coefficient | Coefficient in `Qref = coefficient * upstream_area_km2 ** exponent`; default 0.333, finite and positive. Qref is in m3/s and uses total upstream drainage area from `mini.gtp`, including the current catchment. Coefficient units are (m3/s)/(km2)^exponent. |
| reference_discharge_exponent | Exponent in the reference-discharge law; default 0.7, finite and positive. |
| muskingum_substep_count | Positive integer substeps per model timestep; default 24. Sets routing timestep, reach discretization, and boundary-array size. The existing maximum reach count still applies. |
| boundaries_enabled | 0 default, 1 enables prescribed discharge and external stage |
| wind_stress_enabled | 0 default, 1 enables directional wind momentum |
| lateral_connections_enabled | 0 default, 1 enables additional open or overbank connections |

Each switch accepts 0 or 1. Wind and additional connections require `routing_mode=1`;
boundaries support both routing methods. Disabled inputs require no files.
The retired `/model/` keys `reservoir_method`, `reservoir_substitution_enabled` and
`reservoir_count` produce a migration error even at their old disabled values.
Remove those keys and migrate outgoing releases to `boundaries.txt`.

### output

Every output flag is an integer: 1 writes the stream and 0 disables it.

write_discharge, write_water_surface_elevation, write_flooded_level,
write_runoff, write_soil_water, write_soil_saturation,
write_total_water_storage, write_surface_water, write_evapotranspiration,
write_interception_evaporation, write_soil_vegetation_evapotranspiration,
write_open_water_evaporation, write_water_hru_evaporation,
write_potential_open_water_evaporation, write_groundwater_storage,
write_subsurface_storage, write_surface_storage, write_interception_storage,
write_groundwater_flux, write_subsurface_flux, write_surface_flux, and
write_flooded_area are the complete output key set.

## Input files

### Static text inputs

| File | Format and ordering |
| --- | --- |
| vegetation.par | Four parameter blocks. Each HRU row has a 10-character identifier, 12 monthly values in five-character numeric fields read with F5.2, 12 monthly names/labels, and four fixed fields. |
| hru.def | Reference dictionary for HRU labels. The Fortran reader does not open it; parameter row order in vegetation.par and soil.par defines the runtime correspondence. The current fixture lists blc_01 through blc_09. |
| climate.reg | Header followed by one two-integer climate-region record per catchment. |
| mini.gtp | Header followed by catchment records in input order. The fixed legacy fields are catchment sequence/id, area and drainage geometry, network/subbasin fields, routing parameters, and six geometry/parameter values, followed by the HRU percentages. |
| soil.par | HRU calibration rows use A10 identifiers and the existing fixed F8.3, F8.1, and F8.6 numeric fields, followed by subbasin routing parameter rows. |
| floodplain_stage_area.txt | Text stage-area records: catchment index, bottom/elevation value, stage/elevation, and area. |
| boundaries.txt | General outgoing discharge and external downstream stage definitions; layout below. |
| wind_parameters.txt | Sparse catchment wind coefficients and direction references; layout below. |
| floodplain_connections.txt | Explicit additional connection geometry; layout below. |
| observed_discharge.dat | Observed discharge fixture used by regression and performance tooling; the Fortran model reader does not open it. |
| hotstart_schedule.txt | Hotstart timestep schedule read as integer records. |

Surface resistance is supplied as an absolute value in s/m. `soil.par` supplies
WC directly: active soil HRUs (WM > 0.001 mm and HRU percentage >= 0.0001 in an
enabled catchment, after redistribution) require finite 0 < WC < 1 to keep the
threshold denominators defined. Kinf is the finite, nonnegative floodplain
infiltration rate in mm/day; zero disables infiltration. Flooded-area and soil
saturation factors and timestep conversion are applied to that supplied rate.

Existing parameter files require review against this
[absolute-parameter input contract](../migration/overview.md#absolute-parameter-inputs).

Numeric text fields and row ordering are preserved. The descriptive HRU labels
blc_01 through blc_09 replace the old labels without changing any numeric row
data.

### River extension text conventions

The new files use whitespace-separated tokens. Blank lines and `#` comments
are ignored; commented headers in the examples are optional. Numeric values
must be finite. Catchment numbers are one-based positions in the core input
ordering, rather than external station identifiers. IDs are unique within
their table and at most 64 characters. Boundary and series IDs contain only
letters, digits, underscores and hyphens; references omit the `.txt` suffix.

All boundary and wind-direction series contain exactly five columns:

```text
# year month day hour value
1979 1 1 0 120.0
1979 1 2 0 140.0
1979 1 3 0 140.0
```

Dates must be valid, hours range from 0 to 23, and timestamps increase strictly.
There are no minute or validity columns. Missing-data preparation occurs
externally. Inertial discharge may be negative; MC discharge must be nonnegative. Zero is valid for both.
Every referenced series has at least two samples, starts at or before
simulation start, and closes coverage through
`timestep_count * model_timestep` seconds after that start. The core advances
the interval labeled by `simulation_end` as well: a run labeled 00:00 through
01:00 at an hourly timestep requires coverage through 02:00.

### Prescribed boundaries

`input/boundaries.txt` defines each condition:

```text
# boundary_id catchment condition mode value_or_series
release 42 discharge interval_mean release
tributary 87 discharge constant 12.5
outlet_level 120 stage instantaneous outlet_level
```

| Field | Meaning |
| --- | --- |
| boundary_id | Unique diagnostic identifier |
| catchment | Active catchment whose outgoing connection is controlled |
| condition | `discharge` in m3/s or `stage` in metres |
| mode | `constant`, `instantaneous`, or discharge-only `interval_mean` |
| value_or_series | Numeric constant or ID of `boundary_series/<id>.txt` |

Only one condition can target an outgoing connection. Internal discharge
requires an active downstream catchment. Positive discharge follows the
network. Inertial negative discharge reverses the transfer and supplies external inflow at an outlet. MC rejects negative discharge and stage during initialization. Stage applies only to external outlets and
uses the geometry elevation datum; it supplies the downstream level to
momentum without resetting the catchment's own stage or storage.

The series file is `input/boundary_series/release.txt` for reference `release`.
Instantaneous discharge is linearly interpolated and integrated exactly over
each routing substep. Interval-mean discharge holds the value at each sample
until the next timestamp; the last sample closes coverage. Stage is linearly
interpolated at each substep start. A numeric constant requires no series file.
Several definitions may reference a common series ID.

The [boundary formulation](../model/river-boundaries.md) describes donor
limiting and volume diagnostics. Rating curves, datum offsets and reservoir
operating decisions remain external.

### Wind parameters and direction

`input/wind_parameters.txt` lists only catchments selected for wind stress:

```text
# catchment river_azimuth_deg stress_coefficient direction_series
42 90.0 2.0e-5 lake_wind
43 110.0 2.0e-5 lake_wind
```

| Field | Meaning |
| --- | --- |
| catchment | Unique catchment index |
| river_azimuth_deg | Downstream bearing clockwise from north, 0 to 360 degrees |
| stress_coefficient | Actual nonnegative dimensionless coefficient; `2e-5` means 0.00002 |
| direction_series | ID of `wind_direction/<id>.txt` |

Unlisted catchments have zero stress. A listed zero coefficient also loads no
direction file. Referenced files are shared by ID and loaded only for nonzero
coefficients. For `lake_wind`, the file is `input/wind_direction/lake_wind.txt`:

```text
# year month day hour direction_deg
1979 1 1 0 270.0
1979 1 2 0 300.0
1979 1 3 0 300.0
```

Direction is the meteorological **from** bearing clockwise from north, in
0 to 360 degrees; 360 normalizes to zero. The latest direction sample at the
outer model interval's start is held throughout its routing substeps. Speed
comes from the existing core `wind_speed` field, selected by
`use_wind_timeseries` or monthly climatology. This common input is the raw
10 m wind speed in m/s. The same meteorology also drives land evapotranspiration,
which applies its existing wind transformations. River wind stress uses the raw
speed and holds the resulting source at the outer-interval start. Active stress requires
finite nonnegative speed. There is no additional direction binary stream.
The [wind formulation](../model/wind-stress.md) defines projection and units.

### Additional connection geometry

`input/floodplain_connections.txt` contains exactly eight columns:

```text
# connection_id from to mode width_m distance_m manning_n sill_elevation_m
branch_a 42 43 open 40.0 1500.0 0.035 98.0
spill_a 42 51 overbank 120.0 500.0 0.060 103.0
```

| Field | Meaning |
| --- | --- |
| connection_id | Unique connection ID, also used in restart |
| from, to | Distinct active inertial catchment indices |
| mode | `open` or `overbank` |
| width_m, distance_m | Positive connection width and flow-path distance in metres |
| manning_n | Positive Manning roughness, s/m^(1/3) |
| sill_elevation_m | Sill in the water-surface elevation datum, metres |

Positive discharge follows `from` to `to`. The donor must be above the sill;
`overbank` also requires donor depth above bankfull. Enabled connections require
at least one record. Their number can exceed the catchment count. This table
belongs to the explicit connection implementation; the dormant pseudo-2D solver and switch have been removed. See the
[connection formulation](../model/lateral-connections.md).

### Binary forcing inputs

precipitation.bin and the optional meteorological series are direct-access,
unformatted records. Each record contains catchment_count single-precision
values in catchment index order:

- precipitation.bin: precipitation depth for the timestep, normally mm;
- air_temperature.bin: air temperature, degrees Celsius;
- solar_radiation.bin: radiation or the configured sunshine representation;
- relative_humidity.bin: relative humidity, percent;
- wind_speed.bin: raw wind speed at 10 m, m/s; and
- air_pressure.bin: atmospheric pressure, kPa.

monthly_climatology.bin stores the monthly climatology in the legacy record
order: 12 temperature values, 12 relative-humidity values, 12 radiation
values, 12 wind values, and 12 pressure values for each climate cell. The
existing precision and direct-access record length are authoritative.

flood_stage.bin and flood_area.bin retain their existing names and binary
layouts. Stage data use the bottom-elevation records expected by the flood
table builder; area data provide the fixed floodplain point records. Their
byte order and precision are defined by the source records, not by the
filename extension.

## Hotstarts

Hotstarts are named runoff_state_DATE.bin and
inertial_state_DATE.bin, where DATE is the existing YYYYMMDDHH date string.
The water-balance file stores the legacy state vector in its existing order:
HRU soil/interception state, catchment reservoir state, routing state, and
other water-balance values. The inertial file stores nine successive
double-precision arrays, each containing `catchment_count` values in catchment
index order. The field order is inertial discharge, water depth, water-surface
elevation, previous volume, current volume, flooded area, stage table index,
reserved zero face-discharge slot, and neighbor discharge.

`hotstart_schedule.txt` is loaded for write mode 2; the current writer does
not consult that schedule. Modes 2 and 3 call the writer at each timestep
start; modes 1 and 3 also write after the loop. See the
[execution lifecycle](execution-and-data-flow.md#hotstart-and-shutdown).
Record lengths are calculated from
the actual single- or double-precision vectors, preserving compatibility between
the validated Intel and Linux GNU builds.

When additional connections are enabled, every checkpoint also includes
`hotstart/connection_state_DATE.txt`:

```text
MGB_CONNECTION_STATE_V1
# connection_id from to mode width_m distance_m manning_n sill_elevation_m discharge_m3_s
branch_a 12 19 1 4.00000000000000000e+00 8.00000000000000000e+02 2.99999999999999989e-02 1.02000000000000000e+02 1.23456789012345669e+00
spill_a 12 27 2 1.80000000000000000e+01 2.50000000000000000e+02 5.00000000000000028e-02 1.03500000000000000e+02 0.00000000000000000e+00
```

The required first data record identifies the version. Each subsequent record
stores one connection's ordered endpoints, mode (`1` open, `2` overbank), numerical
geometry and authoritative accepted discharge. Real64 values use 17 digits after
the decimal in scientific notation and round-trip at full precision. Restart
requires an exact match to the configured ID set and each ID's ordered endpoints,
mode, width, distance, Manning roughness and sill elevation. Whole connection
records may be reordered. Reversing the endpoints or changing geometry requires
a fresh simulation. Missing companions, unsupported versions, missing or unknown
IDs, duplicates, incompatible geometry, malformed or overlong records and
nonfinite values stop initialization. New runs start these flows at zero.
The main binary layout retains its catchment-sized face slot as serialization-only zeros. Additional connections have one authoritative accepted history in the ID-keyed companion.

MC checkpoints also require `hotstart/muskingum_state_DATE.txt`. The first line is
`MGB_MC_STATE_V1`; the second is the catchment count. Four records follow for each
catchment in order: catchment/downstream/reach-count/method; seven routing and geometry
configuration values; three component water stores plus current incoming/outgoing/local
Q; and the complete `reach_count+1` discharge profile. Numeric records have exact field
counts, finite values and 17-digit real64 serialization. Configuration values are
Muskingum timestep, wave celerity, reference Q, river length, width, slope and roughness.
The reader verifies ordering, topology, method, reach count and configuration. Missing,
malformed, nonfinite or incompatible companions stop initialization. These exact stores
and histories replace the rounded MC values in the unchanged main binary payload.
Land/ET restart equivalence remains a separate issue.

## Output files

Each enabled output is a direct-access unformatted stream. Record number is
the model timestep. Each record contains catchment_count single-precision
values in catchment index order, with no header. The values and units are:

| File | Value |
| --- | --- |
| discharge.bin | River discharge, m3/s |
| level.bin | Water-surface elevation, m |
| flooded_level.bin | HAND-relative flooded level, m |
| runoff.bin | Total catchment runoff, mm |
| soil_water.bin | Soil water, mm |
| soil_saturation.bin | Soil saturation degree |
| total_water_storage.bin | Terrestrial water storage, mm |
| surface_water.bin | Surface-water volume/depth output, mm |
| evapotranspiration.bin | Total evapotranspiration, mm |
| interception_evaporation.bin | Interception evaporation, mm |
| soil_vegetation_evapotranspiration.bin | Soil plus vegetation ET, mm |
| open_water_evaporation.bin | Dynamic open-water evaporation, mm |
| water_hru_evaporation.bin | Water-HRU evaporation, mm |
| potential_open_water_evaporation.bin | Potential open-water evaporation, mm |
| groundwater_storage.bin | Groundwater storage depth, mm |
| subsurface_storage.bin | Subsurface storage depth, mm |
| surface_storage.bin | Surface storage depth, mm |
| interception_storage.bin | Interception storage, mm |
| groundwater_flux.bin | Groundwater flux depth, mm |
| subsurface_flux.bin | Subsurface flux depth, mm |
| surface_flux.bin | Surface flux depth, mm |
| flooded_area.bin | Flooded area, square kilometres |

`discharge.bin` records the method's outgoing discharge at the end of the outer
interval. For MC this is the final routing-segment endpoint Q. For inertial routing
it is the accepted mean Q over the last hydraulic substep. Neither value is an
outer-interval mean; integrated prescribed-boundary transfers are recorded below.

The model also writes model.log. Regression fixtures may contain
model_performance.txt and soil_diagnostics.txt; these are descriptive fixture
names and do not change the underlying text fields.

Enabled prescribed boundaries write `output/boundary_fluxes.txt` with one
record per boundary and outer model interval:

```text
# step boundary_id requested_m3 accepted_m3 unmet_m3
1 release 86400.0 80000.0 6400.0
```

Requested and accepted volumes are signed. Unmet volume sums absolute
substep shortages, so reversals cannot cancel them. For stage conditions,
requested volume accumulates the unconstrained momentum candidate before donor limiting. These
diagnostics describe the river transfer; existing land/river vertical-flux
accounting retains its core formulation.

## Precision and compatibility

The .bin extension describes a binary payload, not a newly defined encoding.
The source open statements and `INQUIRE(IOLENGTH=...)` results define the record
lengths, precision, access mode, and ordering. Compiler portability does not
convert payloads, rescale numerical fields, add headers, or provide legacy aliases.
