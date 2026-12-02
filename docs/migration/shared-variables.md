# Shared-variable mapping

The historical `VARS_MAIN` and `VARS_INERC` globals now have explicit domain
owners under `src/common/types`. Each section names its source and owning type;
component names refer to the type, while application instance names remain
local. The [components reference](../architecture/components-and-dependencies.md#domain-types)
describes ownership and [routine-local mapping](routine-locals.md) records
calculation temporaries.

Catchment/HRU arrays use `(catchment, HRU)`, soil coefficients use
`(subbasin, HRU)`, vegetation coefficients use `(HRU, month, climate region)`,
and floodplain tables use `(point, catchment)`. Discharge is m³/s, volume is m³,
and water-balance depths are generally mm per outer timestep. Original kinds
and dimensions are retained.

## File-unit constants — `src/io/file_units.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `FILFIX` | `io_unit_config` | File-unit constant |
| `FILVAR` | `io_unit_fixed_parameter` | File-unit constant |
| `FILUSO` | `io_unit_calibrated_parameter` | File-unit constant |
| `FILHIG` | `io_unit_catchment_data` | File-unit constant |
| `FILCLIREG` | `io_unit_climate_region` | File-unit constant |
| `FILSUBS` | `io_unit_substitution_flow` | File-unit constant |
| `FILSTAGE` | `io_unit_flood_stage` | File-unit constant |
| `FILAREA` | `io_unit_flood_area` | File-unit constant |
| `FILCLIMATEbin` | `io_unit_climatology` | File-unit constant |
| `FILHOTSTART_WB` | `io_unit_water_balance_hotstart` | File-unit constant |
| `FILHOTSTART_Inert` | `io_unit_inertial_hotstart` | File-unit constant |
| `FILLOG` | `io_unit_log` | File-unit constant |
| `FILCOTAREA` | `io_unit_stage_area` | File-unit constant |
| `FILFACE` | `io_unit_face_connection` | File-unit constant |
| `FILHOTLIST` | `io_unit_hotstart_list` | File-unit constant |
| `FILPLU` | `io_unit_precipitation` | File-unit constant |
| `FILTEMP` | `io_unit_temperature` | File-unit constant |
| `FILRAD` | `io_unit_radiation` | File-unit constant |
| `FILRELH` | `io_unit_relative_humidity` | File-unit constant |
| `FILWIND` | `io_unit_wind` | File-unit constant |
| `FILPRES` | `io_unit_pressure` | File-unit constant |
| `FIL_FLOW` | `io_unit_discharge_output` | File-unit constant |
| `FIL_ET` | `io_unit_et_output` | File-unit constant |
| `FIL_WSE` | `io_unit_water_surface_elevation_output` | File-unit constant |
| `FIL_HAND` | `io_unit_hand_output` | File-unit constant |
| `FIL_TWS` | `io_unit_total_water_storage_output` | File-unit constant |
| `FIL_FLOOD` | `io_unit_flooded_area_output` | File-unit constant |
| `FIL_SSATD` | `io_unit_soil_saturation_output` | File-unit constant |
| `FIL_ETINT` | `io_unit_interception_et_output` | File-unit constant |
| `FIL_ETSOILVEG` | `io_unit_soil_vegetation_et_output` | File-unit constant |
| `FIL_ETOPENW` | `io_unit_open_water_et_output` | File-unit constant |
| `FIL_SOILWATER` | `io_unit_soil_water_output` | File-unit constant |
| `FIL_VBAS` | `io_unit_groundwater_storage_output` | File-unit constant |
| `FIL_VINT` | `io_unit_subsurface_storage_output` | File-unit constant |
| `FIL_VSUP` | `io_unit_surface_storage_output` | File-unit constant |
| `FIL_VINTERC` | `io_unit_interception_storage_output` | File-unit constant |
| `FIL_DBAS` | `io_unit_groundwater_flux_output` | File-unit constant |
| `FIL_DINT` | `io_unit_subsurface_flux_output` | File-unit constant |
| `FIL_DSUP` | `io_unit_surface_flux_output` | File-unit constant |
| `FIL_SURFWAT` | `io_unit_surface_water_output` | File-unit constant |
| `FIL_RUNOFF` | `io_unit_runoff_output` | File-unit constant |
| `FIL_ETURHWAT` | `io_unit_water_hru_et_output` | File-unit constant |
| `FIL_POTETWAT` | `io_unit_potential_open_water_et_output` | File-unit constant |

## Module constants — `src/common/types/configuration.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `NUP` | `max_hru_count` | Maximum HRU capacity; value 12 retained |
| `NBP` | `max_subbasin_count` | Maximum subbasin capacity; value 505 retained |
| `NUMUSK` | `max_muskingum_reach_count` | Maximum Muskingum reach subdivisions; value 150 retained |
| `g` | `gravity` | Gravitational acceleration, 9.81 m/s² |

## io_settings — `src/common/types/configuration.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `INPUT_DIRECTORY` | `io_settings%input_directory` | Input directory prefix |
| `OUTPUT_DIRECTORY` | `io_settings%output_directory` | Output directory prefix |
| `INPUT_DIRECTORY_HOTSTART` | `io_settings%hotstart_input_directory` | Hotstart directory prefix |
| `flag_ReadHot` | `io_settings%hotstart_read_mode` | Hotstart read mode |
| `flag_WriteHot` | `io_settings%hotstart_write_mode` | Hotstart write mode |
| `WriteHotFile(:)` | `io_settings%hotstart_write_schedule(:)` | Scheduled write steps |
| `flag_OUT_FLOW` | `io_settings%write_discharge` | Forcing or output selection flag |
| `flag_OUT_WSE` | `io_settings%write_water_surface_elevation` | Forcing or output selection flag |
| `flag_OUT_HAND` | `io_settings%write_flooded_level` | Forcing or output selection flag |
| `flag_OUT_RUNOFF` | `io_settings%write_runoff` | Forcing or output selection flag |
| `flag_OUT_SM` | `io_settings%write_soil_water` | Forcing or output selection flag |
| `flag_OUT_SSATD` | `io_settings%write_soil_saturation` | Forcing or output selection flag |
| `flag_OUT_TWS` | `io_settings%write_total_water_storage` | Forcing or output selection flag |
| `flag_OUT_SURFWAT` | `io_settings%write_surface_water` | Forcing or output selection flag |
| `flag_OUT_ET` | `io_settings%write_evapotranspiration` | Forcing or output selection flag |
| `flag_OUT_ETINT` | `io_settings%write_interception_evaporation` | Forcing or output selection flag |
| `flag_OUT_ETSOILVEG` | `io_settings%write_soil_vegetation_evapotranspiration` | Forcing or output selection flag |
| `flag_OUT_ETOPENWAT` | `io_settings%write_open_water_evaporation` | Forcing or output selection flag |
| `flag_OUT_ETURHWAT` | `io_settings%write_water_hru_evaporation` | Forcing or output selection flag |
| `flag_OUT_POTETWAT` | `io_settings%write_potential_open_water_evaporation` | Forcing or output selection flag |
| `flag_OUT_VBAS` | `io_settings%write_groundwater_storage` | Forcing or output selection flag |
| `flag_OUT_VINT` | `io_settings%write_subsurface_storage` | Forcing or output selection flag |
| `flag_OUT_VSUP` | `io_settings%write_surface_storage` | Forcing or output selection flag |
| `flag_OUT_VINTERC` | `io_settings%write_interception_storage` | Forcing or output selection flag |
| `flag_OUT_DBAS` | `io_settings%write_groundwater_flux` | Forcing or output selection flag |
| `flag_OUT_DINT` | `io_settings%write_subsurface_flux` | Forcing or output selection flag |
| `flag_OUT_DSUP` | `io_settings%write_surface_flux` | Forcing or output selection flag |
| `flag_OUT_FLAREA` | `io_settings%write_flooded_area` | Forcing or output selection flag |

## run_settings — `src/common/types/configuration.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `NT` | `run_settings%timestep_count` | Number of meteorological timesteps |
| `DTP` | `run_settings%model_timestep` | Meteorological timestep, seconds |
| `SUBini` | `run_settings%first_subbasin` | Inclusive simulated subbasin limits |
| `SUBfim` | `run_settings%last_subbasin` | Inclusive simulated subbasin limits |

## simulation_clock — `src/common/types/configuration.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `iday` | `simulation_clock%day` | Current calendar fields |
| `imonth` | `simulation_clock%month` | Current calendar fields |
| `iyear` | `simulation_clock%year` | Current calendar fields |
| `ihour` | `simulation_clock%hour` | Current calendar fields |
| `iminute` | `simulation_clock%minute` | Current calendar fields |
| `jday` | `simulation_clock%julian_day` | Current Julian date |

## output_buffers — `src/io/output_io.f90`

| Legacy variable | Current component | Meaning |
| --- | --- | --- |
| `QTUDO(:)` | `output_buffers%q_river_output(:)` | Discharge output buffer, m³/s per catchment |
| `YTUDO(:)` | `output_buffers%water_surface_elevation_output(:)` | Water-surface elevation output buffer, m |
| `TWSTUDO(:)` | `output_buffers%total_water_storage_output(:)` | Total water storage output buffer, mm |
| `ALAGTUDO(:)` | `output_buffers%flooded_area_output(:)` | Flooded area output buffer, km² |
| `HANDTUDO(:)` | `output_buffers%hand_output(:)` | HAND-relative flooded-level output buffer, m |
| `POTETWAT(:)` | `output_buffers%potential_open_water_et_output(:)` | Potential open-water ET output buffer, mm |
| `QCELTUDO(:)` | `output_buffers%catchment_q_output(:)` | Surface-water depth and catchment discharge output buffers |

## evapotranspiration_diagnostics — `src/common/types/diagnostics.f90`

| Legacy variable | Current component | Meaning |
| --- | --- | --- |
| `EVAPTUDO(:)` | `evapotranspiration_diagnostics%total(:)` | Total evapotranspiration diagnostic accumulator, mm |
| `ETINTERC(:)` | `evapotranspiration_diagnostics%interception(:)` | Component evapotranspiration diagnostic accumulators, mm |
| `ETSOILPLANT(:)` | `evapotranspiration_diagnostics%soil_vegetation(:)` | Component evapotranspiration diagnostic accumulators, mm |
| `ETOPENWAT(:)` | `evapotranspiration_diagnostics%open_water(:)` | Component evapotranspiration diagnostic accumulators, mm |
| `EVAPURHAGUA(:)` | `evapotranspiration_diagnostics%water_hru(:)` | Component evapotranspiration diagnostic accumulators, mm |

## land_diagnostics — `src/common/types/diagnostics.f90`

| Legacy variable | Current component | Meaning |
| --- | --- | --- |
| `WSATDEGREE(:)` | `land_diagnostics%soil_saturation(:)` | Soil saturation diagnostic accumulator, dimensionless |
| `SOILWATER(:)` | `land_diagnostics%soil_water(:)` | Soil, capillary, and interception diagnostic accumulators, mm |
| `CAPWATER(:)` | `land_diagnostics%capillary_water(:)` | Soil, capillary, and interception diagnostic accumulators, mm |
| `VINTERC(:)` | `land_diagnostics%interception_storage(:)` | Soil, capillary, and interception diagnostic accumulators, mm |
| `VBASMMDIA(:)` | `land_diagnostics%groundwater_storage_depth(:)` | Storage-depth diagnostic accumulators, mm |
| `VINTMMDIA(:)` | `land_diagnostics%subsurface_storage_depth(:)` | Storage-depth diagnostic accumulators, mm |
| `VSUPMMDIA(:)` | `land_diagnostics%surface_storage_depth(:)` | Storage-depth diagnostic accumulators, mm |
| `DBASMMDIA(:)` | `land_diagnostics%groundwater_runoff_depth(:)` | Runoff-depth diagnostic accumulators, mm/timestep |
| `DINTMMDIA(:)` | `land_diagnostics%subsurface_runoff_depth(:)` | Runoff-depth diagnostic accumulators, mm/timestep |
| `DSUPMMDIA(:)` | `land_diagnostics%surface_runoff_depth(:)` | Runoff-depth diagnostic accumulators, mm/timestep |

## river_diagnostics — `src/common/types/diagnostics.f90`

| Legacy variable | Current component | Meaning |
| --- | --- | --- |
| `QITUDO(:)` | `river_diagnostics%incremental_q(:)` | Incremental discharge diagnostic accumulator, m³/s |
| `QBASTUDO(:)` | `river_diagnostics%groundwater_q(:)` | Groundwater-flow diagnostic accumulator, m³/s |
| `SURFWAT(:)` | `river_diagnostics%surface_water(:)` | Surface-water depth and catchment discharge diagnostic accumulators |

## water_diagnostics — `src/common/types/diagnostics.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `ET(:,:)` | `water_diagnostics%evapotranspiration(:,:)` | HRU evapotranspiration; `(catchment, HRU)`, mm/timestep |
| `TWS(:)` | `water_diagnostics%grace_total_water_storage(:)` | Legacy GRACE comparison storage; current declaration remains allocated and initialized, with no active calculation call site |
| `TWS2(:)` | `water_diagnostics%total_water_storage(:)` | Legacy catchment terrestrial-storage accumulator; current total terrestrial storage, mm |

## catchment_geometry — `src/common/types/geometry.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `NC` | `catchment_geometry%catchment_count` | Number of catchments |
| `NU` | `catchment_geometry%hru_count` | Number of HRUs |
| `NREG` | `catchment_geometry%climate_region_count` | Number of climate regions |
| `NB` | `catchment_geometry%subbasin_count` | Number of subbasins |
| `IBAC(:)` | `catchment_geometry%catchment_subbasin(:)` | Subbasin index for each catchment; catchment vector |
| `CELJUS(:)` | `catchment_geometry%downstream_catchment(:)` | Downstream catchment index; catchment vector |
| `OD(:)` | `catchment_geometry%catchment_order(:)` | Catchment traversal/order code from `mini.gtp`; catchment vector |
| `ACEL(:)` | `catchment_geometry%catchment_area(:)` | Local catchment area, km² |
| `ACUR(:)` | `catchment_geometry%drainage_area(:)` | Upstream drainage area, km² |
| `LCEL(:)` | `catchment_geometry%longest_reach_length(:)` | Longest internal reach length, km; minimum 0.001 km |
| `HCEL(:)` | `catchment_geometry%longest_reach_slope(:)` | Longest internal reach slope; supplied geometry units |
| `X(:)` | `catchment_geometry%catchment_lon(:)` | Catchment centroid coordinates in the input coordinate convention |
| `Y(:)` | `catchment_geometry%catchment_lat(:)` | Catchment centroid coordinates in the input coordinate convention |
| `REGCLI(:)` | `catchment_geometry%climate_region(:)` | Climate-region index; catchment vector |
| `PUSO(:,:)` | `catchment_geometry%hru_percentage(:,:)` | HRU area share, percent; `(catchment, HRU)` |
| `AUSO(:)` | `catchment_geometry%hru_name(:)` | HRU row identifiers; one character label per HRU |
| `KCB(:)` | `catchment_geometry%catchments_per_subbasin(:)` | Catchment count by subbasin |
| `IEXUT(:)` | `catchment_geometry%subbasin_outlet_catchment(:)` | Outlet catchment index for each subbasin |

## river_geometry — `src/common/types/geometry.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `nFACE` | `river_geometry%face_count` | Number of pseudo-2D face connections |
| `SRIO(:)` | `river_geometry%river_length(:)` | Main river length, km; current reader enforces a 2.5 km minimum |
| `DECL(:)` | `river_geometry%river_slope(:)` | Main river slope; input m/km converted to m/m during loading |
| `BRIO(:)` | `river_geometry%river_width(:)` | Channel width, m |
| `RUGMAN(:)` | `river_geometry%n_manning(:)` | Manning roughness, s/m¹ᐟ³; catchment vector |
| `nMan(:)` | `river_geometry%n_manning(:)` | Manning roughness, s/m¹ᐟ³; catchment vector |
| `HRIO(:)` | `river_geometry%bankfull_depth(:)` | Bankfull channel depth, m |
| `NPFL(:)` | `river_geometry%floodplain_point_count(:)` | Number of floodplain stage-area points; catchment vector |
| `ZFUNDOFL(:)` | `river_geometry%floodplain_bottom_elevation(:)` | Floodplain bottom elevation, m |
| `ZFL(:,:)` | `river_geometry%floodplain_elevation(:,:)` | Floodplain point elevations, m; `(point, catchment)` |
| `AFL(:,:)` | `river_geometry%floodplain_area(:,:)` | Floodplain area, km²; `(point, catchment)` |
| `nFACECAT1(:)` | `river_geometry%face_catchment_1(:)` | Catchment indices at each face endpoint |
| `nFACECAT2(:)` | `river_geometry%face_catchment_2(:)` | Catchment indices at each face endpoint |
| `nFACEY1(:)` | `river_geometry%first_face_elevation(:)` | Face endpoint elevations, m |
| `nFACEY2(:)` | `river_geometry%second_face_elevation(:)` | Face endpoint elevations, m |
| `nFACEDX(:)` | `river_geometry%face_distance(:)` | Distance between face endpoints, m |

## canopy_state — `src/common/types/land.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `SI(:,:)` | `canopy_state%interception_storage(:,:)` | Intercepted water storage; `(catchment, HRU)`, mm |

## catchment_parameters — `src/common/types/land.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `CS(:)` | `catchment_parameters%surface_routing_coefficient(:)` | Surface-reservoir delay multiplier; subbasin vector, dimensionless |
| `CI(:)` | `catchment_parameters%subsurface_routing_coefficient(:)` | Subsurface-reservoir delay multiplier; subbasin vector, dimensionless |
| `CB(:)` | `catchment_parameters%groundwater_routing_coefficient(:)` | Groundwater delay; subbasin vector, hours |
| `QESP(:)` | `catchment_parameters%specific_baseflow(:)` | Specific baseflow; subbasin vector, m³/s/km² |
| `TIND(:)` | `catchment_parameters%time_of_concentration(:)` | Catchment time of concentration, seconds |

## catchment_state — `src/common/types/land.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `VBAS(:)` | `catchment_state%groundwater_storage(:)` | Terrestrial linear-reservoir stores, m³ |
| `VINT(:)` | `catchment_state%subsurface_storage(:)` | Terrestrial linear-reservoir stores, m³ |
| `VSUP(:)` | `catchment_state%surface_storage(:)` | Terrestrial linear-reservoir stores, m³ |

## evapotranspiration_inputs — `src/common/types/land.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `PA(:)` | `evapotranspiration_inputs%air_pressure(:)` | Current and monthly atmospheric pressure, kPa; monthly `(catchment, month)` |

## radiation_inputs — `src/common/types/land.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `UR(:)` | `radiation_inputs%relative_humidity(:)` | Current and monthly relative humidity, percent; monthly `(catchment, month)` |
| `doy` | `radiation_inputs%day_of_year` | Day of year |

## soil_parameters — `src/common/types/land.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `WM(:,:)` | `soil_parameters%max_soil_water_storage(:,:)` | Maximum soil-water storage; `(subbasin, HRU)`, mm |
| `B(:,:)` | `soil_parameters%b_arno(:,:)` | ARNO shape parameter; `(subbasin, HRU)`, dimensionless |
| `KBAS(:,:)` | `soil_parameters%groundwater_conductivity(:,:)` | Groundwater conductivity; `(subbasin, HRU)`, mm/day |
| `KINS(:,:)` | `soil_parameters%subsurface_conductivity(:,:)` | Subsurface conductivity; `(subbasin, HRU)`, mm/day |
| `PLAM(:,:)` | `soil_parameters%lambda_brooks_corey(:,:)` | Brooks-Corey index; `(subbasin, HRU)`, dimensionless |
| `CAP(:,:)` | `soil_parameters%max_capillary_flux(:,:)` | Maximum capillary flux; `(subbasin, HRU)`, mm/day |
| `WC(:,:)` | `soil_parameters%capillary_threshold_fraction(:,:)` | Moisture-threshold fraction; `(subbasin, HRU)`, dimensionless |
| `KINF(:,:)` | `soil_parameters%floodplain_infiltration_rate(:,:)` | Legacy floodplain infiltration field; `(subbasin, HRU)`, mm/day; inertial calculations apply the current documented cap/replacement rule |

## soil_state — `src/common/types/land.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `W(:,:)` | `soil_state%soil_water_storage(:,:)` | Soil-water storage; `(catchment, HRU)`, mm |
| `CAF(:,:)` | `soil_state%capillary_flux(:,:)` | Upward capillary flux; `(catchment, HRU)`, mm/timestep |

## vegetation_parameters — `src/common/types/land.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `ALB(:,:,:)` | `vegetation_parameters%albedo(:,:,:)` | Albedo; `(HRU, month, climate region)`, dimensionless |
| `RIAF(:,:,:)` | `vegetation_parameters%leaf_area_index(:,:,:)` | Leaf-area index; `(HRU, month, climate region)`, dimensionless |
| `Z(:,:,:)` | `vegetation_parameters%vegetation_height(:,:,:)` | Vegetation height; `(HRU, month, climate region)`, m |
| `RS(:,:,:)` | `vegetation_parameters%surface_resistance(:,:,:)` | Minimum surface resistance; `(HRU, month, climate region)`, s/m; supplied absolute value |

## atmospheric_forcing — `src/common/types/meteorology.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `P(:)` | `atmospheric_forcing%precipitation(:)` | Catchment precipitation for the current timestep, mm |
| `TA(:)` | `atmospheric_forcing%air_temperature(:)` | Current and monthly air temperature, °C; monthly array `(catchment, month)` |
| `TAMM(:,:)` | `atmospheric_forcing%monthly_air_temperature(:,:)` | Current and monthly air temperature, °C; monthly array `(catchment, month)` |
| `URMM(:,:)` | `atmospheric_forcing%monthly_relative_humidity(:,:)` | Current and monthly relative humidity, percent; monthly `(catchment, month)` |
| `VV(:)` | `atmospheric_forcing%wind_speed(:)` | Current and monthly wind speed, m/s; monthly `(catchment, month)` |
| `VVMM(:,:)` | `atmospheric_forcing%monthly_wind_speed(:,:)` | Current and monthly wind speed, m/s; monthly `(catchment, month)` |
| `SOL(:)` | `atmospheric_forcing%solar_input(:)` | Current and monthly solar input or configured sunshine representation |
| `SOLMM(:,:)` | `atmospheric_forcing%monthly_solar_input(:,:)` | Current and monthly solar input or configured sunshine representation |
| `PAMM(:,:)` | `atmospheric_forcing%monthly_air_pressure(:,:)` | Current and monthly atmospheric pressure, kPa; monthly `(catchment, month)` |
| `XYC(:,:)` | `atmospheric_forcing%climate_station_coordinates(:,:)` | Climate coordinates; `(catchment, coordinate)` |
| `TONTEM(:)` | `atmospheric_forcing%previous_air_temperature(:)` | Retained prior air temperature, °C |

## meteorological_options — `src/common/types/meteorology.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `CLI_INDEX` | `meteorological_options%monthly_radiation_option` | Monthly radiation representation selector |
| `flag_IN_TEMP` | `meteorological_options%use_temperature_timeseries` | Forcing or output selection flag |
| `flag_IN_RAD` | `meteorological_options%use_radiation_timeseries` | Forcing or output selection flag |
| `flag_IN_RH` | `meteorological_options%use_humidity_timeseries` | Forcing or output selection flag |
| `flag_IN_WIND` | `meteorological_options%use_wind_timeseries` | Forcing or output selection flag |
| `flag_IN_PRES` | `meteorological_options%use_pressure_timeseries` | Forcing or output selection flag |

## reservoir_data — `src/common/types/reservoir.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `nSIN` | `reservoir_data%reservoir_count` | Number of reservoir records |
| `flag_RES_SUB` | `reservoir_data%reservoir_substitution_enabled` | Reservoir substitution switch |
| `Ind_Reserv(:)` | `reservoir_data%reservoir_index_by_catchment(:)` | Reservoir index associated with a catchment |
| `iTini_Reserv(:)` | `reservoir_data%reservoir_start_timestep(:)` | First simulation timestep for a reservoir series |
| `Qdefl(:,:)` | `reservoir_data%reservoir_outflow(:,:)` | Reservoir outflow series; `(timestep, reservoir)`, m³/s |

## land_river_exchange — `src/common/types/river.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `QBAS(:)` | `land_river_exchange%groundwater_q(:)` | Catchment runoff components, m³/s |
| `QINT(:)` | `land_river_exchange%subsurface_q(:)` | Catchment runoff components, m³/s |
| `QSUP(:)` | `land_river_exchange%surface_q(:)` | Catchment runoff components, m³/s |
| `EVQ(:)` | `land_river_exchange%open_water_evaporation_q(:)` | Open-water evaporation discharge, m³/s |
| `DINFILT(:)` | `land_river_exchange%floodplain_infiltration(:)` | Floodplain-to-soil infiltration depth, mm/timestep |
| `QCEL1(:)` | `land_river_exchange%catchment_q_previous(:)` | Local catchment-generated discharge at previous and current timestep, m³/s |
| `QCEL2(:)` | `land_river_exchange%catchment_q_current(:)` | Local catchment-generated discharge at previous and current timestep, m³/s |

## river_boundaries — `src/common/types/river.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `NUMSUBST` | `boundary_data%definitions` | Number of substituted catchment flow series |
| `ISUBST(:)` | `river_boundaries%substitution_catchment(:)` | Catchment indices associated with substitution records |
| `QLIDO(:,:)` | `river_boundaries%substituted_q(:,:)` | Substituted discharge; `(substitution series, timestep)`, m³/s |

## river_parameters — `src/common/types/river.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `HDFLAG(:)` | `river_parameters%routing_method(:)` | Per-catchment routing flag read from `mini.gtp`; initialization replaces the array with the global `routing_mode` |
| `NSUBT(:)` | `river_parameters%muskingum_reach_count(:)` | Number of Muskingum reach subdivisions; catchment vector |
| `DT(:)` | `river_parameters%muskingum_timestep(:)` | Internal Muskingum routing timestep, seconds |
| `CEL(:)` | `river_parameters%wave_celerity(:)` | Muskingum-Cunge wave celerity, m/s |
| `QREF(:)` | `river_parameters%reference_q(:)` | Reference discharge used to initialize routing, m³/s |
| `MINIMONT(:,:)` | `river_parameters%upstream_topology(:,:)` | Upstream catchment indices; `(catchment, topology slot)`, with slot 1 storing the count |
| `ZTAB(:,:)` | `river_parameters%stage_table(:,:)` | Stage lookup values, m; `(point, catchment)` |
| `VTAB(:,:)` | `river_parameters%volume_table(:,:)` | Volume lookup values, m³; `(point, catchment)` |
| `ATAB(:,:)` | `river_parameters%area_table(:,:)` | Area lookup values, km²; `(point, catchment)` |
| `CELJUS2(:)` | `river_parameters%routing_downstream_catchment(:)` | Downstream routing index used by reservoir/routing support |

## river_state — `src/common/types/river.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `QM1(:)` | `river_state%incoming_q_previous(:)` | Upstream/incoming routed discharge at previous and current routing timestep, m³/s |
| `QM2(:)` | `river_state%incoming_q_current(:)` | Upstream/incoming routed discharge at previous and current routing timestep, m³/s |
| `QJ1(:)` | `river_state%outgoing_q_previous(:)` | Downstream/outgoing routed discharge at previous and current routing timestep, m³/s |
| `QJ2(:)` | `river_state%outgoing_q_current(:)` | Downstream/outgoing routed discharge at previous and current routing timestep, m³/s |
| `PMB1(:)` | `river_state%incoming_groundwater_fraction_previous(:)` | Previous incoming flow fractions by source; dimensionless |
| `PMI1(:)` | `river_state%incoming_subsurface_fraction_previous(:)` | Previous incoming flow fractions by source; dimensionless |
| `PMS1(:)` | `river_state%incoming_surface_fraction_previous(:)` | Previous incoming flow fractions by source; dimensionless |
| `PMB2(:)` | `river_state%incoming_groundwater_fraction_current(:)` | Current incoming flow fractions by source; dimensionless |
| `PMI2(:)` | `river_state%incoming_subsurface_fraction_current(:)` | Current incoming flow fractions by source; dimensionless |
| `PMS2(:)` | `river_state%incoming_surface_fraction_current(:)` | Current incoming flow fractions by source; dimensionless |
| `PJB1(:)` | `river_state%outgoing_groundwater_fraction_previous(:)` | Previous outgoing flow fractions by source; dimensionless |
| `PJI1(:)` | `river_state%outgoing_subsurface_fraction_previous(:)` | Previous outgoing flow fractions by source; dimensionless |
| `PJS1(:)` | `river_state%outgoing_surface_fraction_previous(:)` | Previous outgoing flow fractions by source; dimensionless |
| `PJB2(:)` | `river_state%outgoing_groundwater_fraction_current(:)` | Current outgoing flow fractions by source; dimensionless |
| `PJI2(:)` | `river_state%outgoing_subsurface_fraction_current(:)` | Current outgoing flow fractions by source; dimensionless |
| `PJS2(:)` | `river_state%outgoing_surface_fraction_current(:)` | Current outgoing flow fractions by source; dimensionless |
| `VRB(:)` | `river_state%groundwater_routing_volume(:)` | Source-attributed Muskingum routing storage, m³ |
| `VRI(:)` | `river_state%subsurface_routing_volume(:)` | Source-attributed Muskingum routing storage, m³ |
| `VRS(:)` | `river_state%surface_routing_volume(:)` | Source-attributed Muskingum routing storage, m³ |
| `QCONTORM(:,:)` | `river_state%incoming_q_boundary(:,:)` | Intra-timestep routing boundary hydrographs; `(catchment, internal substep)`, m³/s |
| `QCONTORJ(:,:)` | `river_state%outgoing_q_boundary(:,:)` | Intra-timestep routing boundary hydrographs; `(catchment, internal substep)`, m³/s |
| `QRIOINI(:,:)` | `river_state%initial_river_q(:,:)` | Initial river discharge per Muskingum reach; `(catchment, reach)`, m³/s |
| `vflow(:)` | `river_state%flow_velocity(:)` | Derived river flow velocity, m/s |
| `Q2fl(:)` | `river_state%inertial_q(:)` | Inertial river discharge, m³/s |
| `Qmont(:)` | `river_state%upstream_q(:)` | Upstream discharge scratch retained in the namespace; current declarations allocate three entries and have no active call sites |
| `Vol1(:)` | `river_state%previous_water_volume(:)` | Previous and current channel/floodplain volume, m³ |
| `Vol2(:)` | `river_state%current_water_volume(:)` | Previous and current channel/floodplain volume, m³ |
| `Area2(:)` | `river_state%current_flooded_area(:)` | Current flooded area, km² |
| `Hfl(:)` | `river_state%water_depth(:)` | Water depth above the channel/floodplain datum, m |
| `Yfl(:)` | `river_state%water_surface_elevation(:)` | Water-surface elevation, m |
| `Q2face(:)` | `river_state%face_q(:)` | Discharge at pseudo-2D faces, m³/s |
| `Q2viz(:)` | `river_state%neighbor_q(:)` | Net neighboring-face discharge by catchment, m³/s |
| `jtab(:)` | `river_state%stage_table_index(:)` | Current stage-volume lookup index |

## routing_options — `src/common/types/river.f90`

| Legacy identifier | Current component | Meaning and migration note |
| --- | --- | --- |
| `alpha` | `routing_options%courant_alpha` | Local-inertial Courant stability factor, dimensionless |
| `thread_count` | `routing_options%thread_count` | OpenMP thread count |
| `flag_opt_rout` | `routing_options%routing_mode` | Global routing selection: 0 Muskingum-Cunge, 1 local inertial |
| `hdFLAG0` | `routing_options%routing_mode` | Global routing selection: 0 Muskingum-Cunge, 1 local inertial |
| `flag_pseudo_two_d` | `routing_options%pseudo_2d_enabled` | Pseudo-2D option; current configuration reader sets it to 0 |
| `bflow_overland` | `routing_options%overland_flow_width` | Overland connection width; current reader initializes it to 10.0 m |
| `xMan_overland` | `routing_options%overland_manning_n` | Overland Manning roughness; current reader initializes it to 0.1 |
| `WSslope` | `routing_options%downstream_water_surface_slope` | Downstream boundary slope; input is m/km and current code stores the converted m/m value |

## Local scratch and historical names

Header parsing scratch belongs to its I/O procedure. Historical identifiers
without a successor remain listed for source translation.

| Legacy identifier | Current identifier | Meaning and migration note |
| --- | --- | --- |
| `NCLI` | — | Legacy temporary alias set equal to `NC`; current code sizes climate station coordinates by catchment and has no separate station count |

## General prescription migration

The historical reservoir and substitution rows above document upstream names.
The general boundary interface replaces their runtime input owners with
`boundary_data` and evaluated `river_boundary_conditions`. Reservoir operating
rules and geometry changes remain outside this branch. The legacy
`river_state%face_q` slot remains in the binary restart payload.
