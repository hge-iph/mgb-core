# Worked river configuration

This example combines an observed release, a local level gauge, a tidal
outlet, a floodplain connection and wind stress. It uses the catchment
ordering and static inputs of the [RS-hydro case](../development/testing.md#release-downloads-and-offline-fixtures).
The two hourly intervals illustrate input timing and signs. The example
uses a cold start because the connection table differs from the full case.

## Configuration and input files

The following entries replace the corresponding values in the inertial
case's existing `input/config.nml` groups. The remaining basin,
meteorological and output settings carry over from that case.

```fortran
&model
    simulation_start = "2024-05-15 00:00"
    simulation_end = "2024-05-15 01:00"
    model_timestep = 3600
    hotstart_read_mode = 0
    hotstart_write_mode = 1
&end
&forcing
    use_wind_timeseries = 1
&end
&routing
    routing_mode = 1
    assimilation_enabled = 1
    boundaries_enabled = 1
    lateral_connections_enabled = 1
    wind_stress_enabled = 1
&end
```

The first two records of `precipitation.bin` and `wind_speed.bin` supply
the intervals starting at 00:00 and 01:00. All paths below are relative
to `input/`. Each table replaces its full-case counterpart.

### Local discharge and stage observations

`assimilation.txt` assigns separate response factors to the release and
the level gauge. The release has a 12-minute response time and the stage
has a two-hour response time.

```text
feed_7742 7742 discharge 0.2
stage_8402 8402 stage 2
```

`assimilation_series/feed_7742.txt` supplies discharge in m³/s. During
the second interval the controller retains the lateral rate learned in the
first interval. A numeric zero would instead supply a new discharge target.

```text
2024 05 15 00 207
2024 05 15 01 NA
```

`assimilation_series/stage_8402.txt` supplies water-surface elevation in
metres in the model datum. Both readings update the storage target.

```text
2024 05 15 00 15.21
2024 05 15 01 15.26
```

### Tidal outlet

`boundaries.txt` assigns an external head to prepared outlet 6422.
Other outlets use the global default.

```text
out_6422 6422 downstream stage interpolated tide
```

`boundary_series/tide.txt` covers the end of the second interval at
02:00. The solver interpolates the external elevation at each substep
start. The local water surface evolves through continuity.

```text
2024 05 15 00 20.00
2024 05 15 01 20.08
2024 05 15 02 20.15
```

### Floodplain exchange and wind

`floodplain_connections.txt` defines a 50 m wide path with a 10 km flow
distance and a sill at 10.47 m. Positive flow leaves cell 658. The actual
donor must be above both the sill and its own bankfull depth.

```text
2 658 7541 overbank 50 10000 0.03 10.47
```

`wind_parameters.txt` assigns a downstream bearing of 187° and a
dimensionless coefficient to catchment 170.

```text
170 187 1e-5 lake
```

`wind_direction/lake.txt` supplies meteorological bearings. The solver
holds 274° during the first hour and 264° during the second. The selected
binary wind speed also feeds evapotranspiration.

```text
2024 05 15 00 274
2024 05 15 01 264
2024 05 15 02 220
```

## Reading the results

The two sites produce four records in `output/assimilation_fluxes.txt`.
For the missing release reading, the step 2 requested volume divided by
3,600 gives the retained rate in m³/s. The step 1 volume divided by 3,600 averages the rate over
the preceding substeps and can imply a different rate.

In the GNU Fortran 13.3 Release run, step 1 added about 12,631 m³ and
withdrew 459,701 m³ at cell 7742. The net withdrawal was 447,070 m³.
Step 2 requested about −838,288 m³, equivalent to −232.86 m³/s. This
matches the rate stored for cell 7742 in the closing checkpoint.

The outlet produces two records in `output/boundary_fluxes.txt`.
Positive accepted volume means export. In the assimilation ledger it
means addition to storage. The connection is internal and transfers
equal volumes between the cells.

The final [checkpoint](../architecture/io-reference.md#hotstarts) carries
the timestamp `2024051502`. Its assimilation companion contains both
sites and its connection companion contains connection 2.
