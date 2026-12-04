# I/O reference

All paths below are relative to the runtime input or output directory selected
by the executable. The model uses direct-access unformatted records for the
binary files. Record lengths are derived with `INQUIRE(IOLENGTH=...)` so Intel
and GNU compilers retain the established physical record layouts.

Runtime file ownership is centralized: `configuration_io` owns `config.nml`,
`static_input_io` owns static parameter, catchment, and floodplain inputs,
`boundary_io` and `wind_io` own the optional river extensions,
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
| boundaries_enabled | 0 default, 1 loads local observation assimilation and downstream hydraulic conditions |
| assimilation_timescale_fraction | Positive finite factor `f`; default 0.2. Local response time defaults to `f * model_timestep` seconds. An explicit site timescale overrides it. |
| assimilation_min_consecutive_observations | Positive integer; default 3. Consecutive instantaneous observations required for a new local correction. One permits every available observation. |
| lateral_connections_enabled | 0 default, 1 enables inertial floodplain connections |
| wind_stress_enabled | 0 default, 1 enables directional wind momentum |

Each switch accepts 0 or 1. Wind requires `routing_mode=1`;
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
| boundaries.txt | Local observation sites, series and response parameters. |
| wind_parameters.txt | Sparse catchment wind coefficients and direction references; layout below. |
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

Boundary and wind-direction series use timestamped text records:

```text
# year month day hour value
1979 1 1 0 120.0
1979 1 2 0 140.0
1979 1 3 0 140.0
```

Dates are valid, hours range from 0 to 23, and timestamps increase strictly.
Wind-direction records require exactly five columns and finite numeric values.
Boundary records also accept a missing value written as `NA` (case-insensitive)
or a timestamp-only row. Omitting a row also represents a missing sample.
Inertial discharge can be negative; MC discharge is nonnegative. Zero is valid.

Interpolated boundary series require two valid samples and coverage through
`timestep_count * model_timestep` seconds after simulation start. The core
advances the interval labeled by `simulation_end` as well. An hourly run labeled
00:00 through 01:00 requires closing coverage through 02:00. Instantaneous
boundary timestamps align with model timestep starts and can cover any subset
of the run. Wind-direction coverage follows its separate requirements below.

### River observations and downstream conditions

`input/boundaries.txt` accepts one local observation per active catchment and one hydraulic condition per active inertial outlet. The optional role `prescription` identifies a local observation. Existing records without a role also identify local observations.

```text
# boundary_id catchment condition mode series_id [timescale_seconds]
release 42 discharge interpolated release 7200
tributary 87 discharge instantaneous tributary
lake 120 stage interpolated lake 86400
```

The unique site ID identifies output and restart records. The series ID selects
`input/boundary_series/<id>.txt`. Several sites may share a series.
Discharge is observed outgoing flow in m³/s. Stage is local water level in
metres in the geometry datum at any inertial catchment. MC accepts nonnegative
discharge observations only.

The optional positive timescale defaults to `assimilation_timescale_fraction * model_timestep`
and must be finite. With an hourly model timestep, the default fraction 0.2 gives
720 seconds. An explicit timescale in a site row takes precedence. Observation
corrections have no amplitude limit. Files with the retired
maximum-flow field require its removal. Missing observations retain the last
estimated lateral correction while freezing the observation update.

Instantaneous local observations update only after
`assimilation_min_consecutive_observations` consecutive model-timestep samples.
An omitted row, timestamp-only row or `NA` breaks the sequence. An incomplete
sequence preserves the held flow and preceding PI residual. A zero observation
counts as available. Multiple routing substeps count the same observation once.
Interpolated targets supply continuous forcing and bypass this gate. Downstream
hydraulic conditions use their own availability and fallback directly.

A labelled `kp` column enables per-site proportional feedback for discharge
observations. The following header identifies the final numeric column; the
optional `role` column follows the existing role syntax.

```text
# boundary_id catchment role condition mode series_id timescale_seconds kp
release 42 prescription discharge interpolated release 7200 0.25
tributary 87 prescription discharge instantaneous tributary 3600 1
lake 120 prescription stage interpolated lake 86400 0
```

The gain is finite, nonnegative and dimensionless, with four as the discharge default.
Positive gains use proportional–integral discharge feedback. The timescale
continues to set integral response. Supply the timescale before a supplied gain.
Rows may omit the gain to use the default. An explicit zero selects integral-only feedback.
Stage observations accept zero as a placeholder in this column.

The header is required before rows containing a gain. Its labels are
`boundary_id catchment [role] condition mode series_id timescale_seconds kp`.
A later `boundary_id` header without `kp` ends that section. Downstream
hydraulic records continue to use their separate format below. An unlabelled
extra numeric field remains an error for the retired maximum-flow setting.

The `assimilation_state_<timestamp>.txt` companion begins with
`MGB_ASSIMILATION_STATE_V1`. Its records contain:

```text
site_id catchment flow previous_error consecutive_count sample_time
```

Flow and preceding discharge residual are in m³/s. The count stores the current
instantaneous observation sequence. Sample time is the absolute Julian time in
seconds of the last checked outer timestep, or -1 before any check. This memory
preserves the gate when restarted input begins at the new simulation start.
The reader accepts earlier `site_id catchment flow [previous_error]` records.
Their count starts at zero; supplied pre-start observations can reconstruct a
complete window. Unknown versions, malformed counts and nonfinite state produce
an input error.

With the default three-observation gate, this instantaneous series first updates
at 02:00, holds its correction from 03:00 through 06:00, and updates again at
07:00. Supplied pre-start observations can qualify the first model timestep.

```text
1979 1 1 0 120.0
1979 1 1 1 125.0
1979 1 1 2 130.0
1979 1 1 3 NA
1979 1 1 4
1979 1 1 5 135.0
1979 1 1 6 138.0
1979 1 1 7 140.0
```

The [assimilation formulation](../model/river-boundaries.md) describes
the controller, storage relaxation and treatment of intermittent observations.

### Outlet and lateral connection inputs

```text
ocean 8529 downstream stage interpolated tide bankfull 0
release 8649 downstream discharge instantaneous outlet_q slope 0.12
lake 6422 downstream bankfull 0.25
estuary 7475 downstream slope 0.05
```

Both hydraulic variables use the common time-series format. Equal interpolated
endpoints give a constant value. The optional final pair supplies the fallback
during missing instantaneous intervals. `bankfull` takes a signed offset in
metres above bankfull elevation. `slope` takes a positive slope in m/km.
A standalone fallback applies throughout the simulation. The model-wide
`downstream_boundary_slope` supplies the default. The outlet ledger records
requested, accepted, unmet, gross exported and gross imported volumes in m³.

With `lateral_connections_enabled=1` in `&routing`, read
`input/floodplain_connections.txt` with whitespace-separated columns:

```text
connection_id from to mode width_m distance_m manning_n sill_elevation_m
channel_1 658 2337 open 50 10000 0.03 16.57
```

The included header is optional. The endpoints use active inertial catchment
IDs. The [connection equations and restart format](../model/lateral-connections.md)
describe signed transfers and momentum storage.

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

The runner loads enabled boundary and wind forcing after routing preparation.
`boundary_io` and `wind_io` share the strict timestamp parser in `series_io`.
Series coverage includes the closing time of the final advanced interval.

## Hotstarts

Hotstarts are named runoff_state_DATE.bin and
inertial_state_DATE.bin, where DATE is the existing YYYYMMDDHH date string.
The water-balance file stores the legacy state vector in its existing order:
HRU soil/interception state, catchment reservoir state, routing state, and
other water-balance values. The inertial file stores nine successive
double-precision arrays, each containing `catchment_count` values in catchment
index order. The field order is inertial discharge, water depth, water-surface
elevation, previous volume, current volume, flooded area, stage table index,
legacy face discharge, and neighbor discharge.

`hotstart_schedule.txt` is loaded for write mode 2; the current writer does
not consult that schedule. Modes 2 and 3 call the writer at each timestep
start; modes 1 and 3 also write after the loop. See the
[execution lifecycle](execution-and-data-flow.md#execution-lifecycle).
Record lengths are calculated from
the actual single- or double-precision vectors, preserving compatibility between
the validated Intel and Linux GNU builds.

A run with local observations also writes `assimilation_state_DATE.txt`.
The [observation record format](#river-observations-and-downstream-conditions)
preserves the retained lateral flow, PI residual and consecutive-observation
window for matching site IDs and catchments. The two binary files retain their
existing layouts.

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
outer-interval mean.

The model also writes model.log. Regression fixtures may contain
model_performance.txt and soil_diagnostics.txt; these are descriptive fixture
names and do not change the underlying text fields.

With assimilation enabled, `output/boundary_fluxes.txt` contains one record
per site and outer timestep. Volumes are artificial lateral water in m³.

```text
# step boundary_id requested_m3 accepted_m3 unmet_m3 added_m3 withdrawn_m3
1 release 86400.0 80000.0 6400.0 82000.0 2000.0
```

Requested is the raw controller or relaxation request. Accepted is the volume
applied to routing and unmet is their signed difference. Gross additions and
withdrawals are nonnegative. Missing observations and incomplete windows retain
the previous flow estimate and continue recording its requested and applied water.

## Precision and compatibility

The .bin extension describes a binary payload, not a newly defined encoding.
The source open statements and `INQUIRE(IOLENGTH=...)` results define the record
lengths, precision, access mode, and ordering. Compiler portability does not
convert payloads, rescale numerical fields, add headers, or provide legacy aliases.
