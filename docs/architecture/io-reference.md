# I/O reference

All paths below are relative to the runtime input or output directory selected
by the executable. The model uses direct-access unformatted records for the
binary files. Record lengths are derived with `INQUIRE(IOLENGTH=...)` so Intel
and GNU compilers retain the established physical record layouts.

Runtime file ownership is centralized: `configuration_io` owns `config.nml`,
`static_input_io` owns static parameter, catchment, and floodplain inputs,
`boundary_io`, `assimilation_io`, `wind_io` and `connection_io` read optional river inputs,
`meteorological_io` owns climatology and forcing streams,
`hotstart_io` owns binary hotstarts, assimilation/connection companions and schedules, `log_io` owns the log,
and `output_io` owns model output streams. `output_io` also writes physical exchange and artificial correction volumes. Scientific modules do not open or close model files.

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
| downstream_boundary_slope | Default inertial outlet slope in m/km, independent of `boundaries_enabled`; converted values at or below 1e-12 m/m select bankfull external head. Muskingum-Cunge does not use it. |
| courant_alpha | CFL stability factor |
| reference_discharge_coefficient | Coefficient in `Qref = coefficient * upstream_area_km2 ** exponent`; default 0.333, finite and positive. Qref is in m3/s and uses total upstream drainage area from `mini.gtp`, including the current catchment. Coefficient units are (m3/s)/(km2)^exponent. |
| reference_discharge_exponent | Exponent in the reference-discharge law; default 0.7, finite and positive. |
| muskingum_substep_count | Positive integer substeps per model timestep; default 24. Sets routing timestep, reach discretization, and boundary-array size. The existing maximum reach count still applies. |
| boundaries_enabled | 0 default, 1 loads per-outlet downstream hydraulic conditions for active inertial outlets |
| assimilation_enabled | 0 default, 1 loads local observation assimilation |
| lateral_connections_enabled | 0 default, 1 enables inertial floodplain connections |
| wind_stress_enabled | 0 default, 1 enables directional wind momentum |

Each extension switch independently accepts 0 or 1. Both routing methods support local discharge assimilation. Local stage assimilation, downstream hydraulic boundaries, lateral connections and wind stress require inertial routing (`routing_mode=1`). Only enabled extensions require their input files.
The [routing capability table](../model/river-routing.md#river-observations-and-external-forcing)
distinguishes network inflow, hydraulic conditions and local observations.
The retired `/model/` keys `reservoir_method`, `reservoir_substitution_enabled` and
`reservoir_count` produce a migration error even at their old disabled values.
Observed release hydrographs migrate to local discharge sites in `assimilation.txt`;
feedback replaces the former exact-release/storage-cap behavior. The
[migration reference](../migration/overview.md#river-boundary-and-substitution-migration)
records the changes to geometry, topology and water accounting.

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
| boundaries.txt | Downstream hydraulic conditions and fallbacks for active inertial outlets. |
| assimilation.txt | Local observation series, catchments, conditions and station response factors. |
| floodplain_connections.txt | Inertial lateral connection endpoints and hydraulic geometry. |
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
are ignored. Numeric values
must be finite. Catchment numbers are one-based positions in the core input
ordering, rather than external station identifiers. Boundary and connection IDs are unique within
their table and at most 64 characters. Assimilation series IDs, boundary IDs and
their series IDs contain only letters, digits, underscores, hyphens and dots.
The names `.` and `..` are invalid. Wind-direction series IDs contain letters,
digits, underscores and hyphens; dots are unsupported. Series references omit
the `.txt` suffix.

Boundary, assimilation and wind-direction series use timestamped text records:

```text
# year month day hour value
1979 1 1 0 120.0
1979 1 2 0 140.0
1979 1 3 0 140.0
```

Dates are valid, hours range from 0 to 23, and timestamps increase strictly.
The format expresses whole hours; minute and second columns are unsupported.
Wind-direction records require exactly five columns and finite numeric values.
Boundary and assimilation records also accept a missing value written as `NA` (case-insensitive)
or a timestamp-only row. Omitting a row also represents a missing sample.
Inertial discharge targets can be negative; Muskingum-Cunge discharge
observations are nonnegative. Zero is valid. Artificial lateral corrections
can have either sign in both routing methods.

Interpolated boundary series require two valid samples and coverage through
`timestep_count * model_timestep` seconds after simulation start. The core
advances the interval labeled by `simulation_end` as well. An hourly run labeled
00:00 through 01:00 requires closing coverage through 02:00. Instantaneous
boundary and observation numeric samples align with model timestep starts and
can cover any subset of the run. Retained samples satisfy both the whole-hour
format and alignment with `simulation_start + k * model_timestep`. Missing-value
rows follow the calendar and ordering rules and are discarded before alignment
validation. For example, hourly instantaneous numeric observations require a
simulation start on a whole hour. Wind-direction
coverage follows its separate requirements below.

### Local observation inputs

`assimilation_enabled=1` loads `input/assimilation.txt`. Each active catchment accepts one condition. A series can serve several catchments with independent response factors. The identifier selects `input/assimilation_series/<series_id>.txt`.

```text
# series_id catchment_id condition f
release 42 discharge 0.2
tributary 87 discharge 2
lake 120 stage 3
```

Every row has exactly four columns. The condition is `discharge` or `stage`; `f` and the resulting response time $\tau=f\Delta t$ are finite and positive. Stage is water-surface elevation in metres in the geometry datum. Inertial discharge is signed m³/s; Muskingum–Cunge discharge is nonnegative m³/s. Assimilation is implicitly instantaneous: the first valid sample at an outer timestep start applies immediately and remains the target during that interval. Missing records, `NA` and omitted values preserve the retained lateral rate. There is no global response factor, proportional gain or observation gate.

The `assimilation_state_<timestamp>.txt` companion begins with `MGB_ASSIMILATION_STATE_V1`. Its records contain:

```text
series_id catchment_id condition flow
```

`flow` is the finite retained signed lateral rate in m³/s. Identity includes series, catchment and condition. A present companion contains every configured station exactly once; extra records for unconfigured catchments are ignored. A missing companion starts a cold controller. The reader validates the header, record fields and configured station identities.

The [assimilation formulation](../model/river-assimilation.md) describes the common response weight, discharge feedback, storage relaxation and observation gaps.

### Downstream hydraulic inputs

`boundaries_enabled=1` loads `input/boundaries.txt`. Each active inertial outlet accepts one hydraulic condition. A series ID selects `input/boundary_series/<id>.txt`. Boundary and assimilation IDs belong to independent tables. The same catchment and ID can occur once in each table.
Eligibility uses the prepared routing topology: the downstream index is
negative and the catchment belongs to an enabled subbasin with inertial
routing. Preparation also makes the active catchment of greatest drainage
area an outlet. A boundary row does not cut an interior link. Muskingum-Cunge
rows are rejected; an empty table defines no overrides.

```text
ocean 8529 downstream stage interpolated tide bankfull 0
release 8649 downstream discharge instantaneous outlet_q slope 0.12
lake 6422 downstream bankfull 0.25
estuary 7475 downstream slope 0.05
```

The `discharge` and `stage` conditions use the common time-series format. Equal interpolated
endpoints give a constant value. The optional final pair supplies the fallback
during missing instantaneous intervals. `bankfull` takes a signed offset in
metres above bankfull elevation. `slope` takes a positive slope in m/km.
A standalone fallback applies throughout the simulation. The model-wide
`downstream_boundary_slope` supplies the default. The outlet ledger records
requested, accepted, unmet, gross exported and gross imported volumes in m³.
The global slope remains read as `real32` before conversion, while per-outlet
numeric fields are `real64`. Equal decimal slopes can therefore produce small
rounding differences between the global and per-outlet forms. Both use the
[inherited fallback cutoff](../model/river-boundaries.md#sampling-and-fallback).
Hydraulic instantaneous values take effect immediately and missing intervals
use fallback. Local assimilation has its own retained correction.
An explicit stage or bankfull definition also supplies depth to the CFL
calculation. The unconfigured global outlet retains its local-depth rule;
even `bankfull 0` can therefore change substeps while preserving the external
head. See [boundary depth and timestep](../model/river-boundaries.md#boundary-depth-and-numerical-timestep).

### Lateral connection inputs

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
comes from the selected core `wind_speed` field and is shared with land
evapotranspiration. Set `use_wind_timeseries=1` to read raw 10 m speed in m/s
from `wind_speed.bin`; the existing monthly selector remains available.
Wind parameter rows contain exactly four columns. Active stress requires
finite nonnegative speed, and routing holds the selected source throughout
each outer interval's substeps.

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

The runner loads enabled boundary, assimilation and wind forcing after routing preparation.
`boundary_io`, `assimilation_io` and `wind_io` share the strict timestamp parser in `series_io`.
Interpolated series coverage includes the closing time of the final advanced interval.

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

A configured hotstart write with local observations also writes
`assimilation_state_DATE.txt`.
The [observation record format](#local-observation-inputs)
preserves the retained lateral flow for matching series IDs, catchments and conditions. The two binary files retain their
existing layouts.

Enabled inertial connections also write `connection_state_DATE.txt`, which
records connection identity, geometry and accepted discharge. A resumed run
uses the same connection definitions and restores this companion with the
two binary files and the assimilation companion.

Binary forcing begins at record one on every execution. For a resumed run,
each enabled meteorological binary, including `precipitation.bin` and
`wind_speed.bin`, starts at the checkpoint time. Timestamped boundary,
observation and direction series retain their calendar timestamps and cover
the resumed interval. Wind inputs carry no checkpoint memory.

### Continuing from a checkpoint

For a continuation at 02:00 after two hourly intervals, the new
`simulation_start` is 02:00 and `hotstart_read_mode=1`. The two binary
state files and applicable companions in `hotstart/` carry that same
timestamp. Each meteorological binary in the continuation starts with
the original third record. The [worked example](../model/river-example.md)
shows the corresponding closing interval.

A missing assimilation companion initializes the retained rates to zero.
During a gap this removes the previous correction until a valid reading
arrives. An enabled connection table requires a matching companion to
recover the accepted face momentum. Reversing endpoints or changing
geometry invalidates that match.

Single-precision land checkpoint values can introduce rounding differences.
Muskingum–Cunge source-component volumes and fractions are outside the
saved state, which limits continuity of source attribution. The
[regression checks](../development/testing.md) compare discharge and
water ledgers over a restart window spanning a gap and recovery.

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

With assimilation enabled, `output/assimilation_fluxes.txt` contains one record
per site and outer timestep. Volumes are artificial lateral water in m³.

```text
# step series_id catchment_id requested_m3 accepted_m3 unmet_m3 added_m3 withdrawn_m3
1 release 42 -86400.0 -80000.0 -6400.0 2000.0 82000.0
```

Requested is the raw controller or relaxation request. Accepted is the volume
applied to routing and unmet is their signed difference. Gross additions and
withdrawals are nonnegative. Missing observations retain
the previous flow estimate and continue recording its requested and applied water.

With downstream boundaries enabled, `output/boundary_fluxes.txt` records physical exchange per configured outlet and outer interval. Positive accepted volume represents net export. Gross export and import are nonnegative.

```text
# step boundary_id requested_m3 accepted_m3 unmet_m3 exported_m3 imported_m3
1 ocean -3000.0 -3000.0 0.0 1000.0 4000.0
```

## Precision and compatibility

The .bin extension describes a binary payload, not a newly defined encoding.
The source open statements and `INQUIRE(IOLENGTH=...)` results define the record
lengths, precision, access mode, and ordering. Compiler portability does not
convert payloads, rescale numerical fields, add headers, or provide legacy aliases.
