module file_units
    use, intrinsic :: iso_fortran_env, only: int32
    implicit none
    private
    public :: io_unit_config
    public :: io_unit_fixed_parameter
    public :: io_unit_calibrated_parameter
    public :: io_unit_catchment_data
    public :: io_unit_climate_region
    public :: io_unit_substitution_flow
    public :: io_unit_flood_stage
    public :: io_unit_flood_area
    public :: io_unit_climatology
    public :: io_unit_water_balance_hotstart
    public :: io_unit_inertial_hotstart
    public :: io_unit_log
    public :: io_unit_stage_area
    public :: io_unit_face_connection
    public :: io_unit_hotstart_list
    public :: io_unit_precipitation
    public :: io_unit_temperature
    public :: io_unit_radiation
    public :: io_unit_relative_humidity
    public :: io_unit_wind
    public :: io_unit_pressure
    public :: io_unit_discharge_output
    public :: io_unit_et_output
    public :: io_unit_water_surface_elevation_output
    public :: io_unit_hand_output
    public :: io_unit_total_water_storage_output
    public :: io_unit_flooded_area_output
    public :: io_unit_soil_saturation_output
    public :: io_unit_interception_et_output
    public :: io_unit_soil_vegetation_et_output
    public :: io_unit_open_water_et_output
    public :: io_unit_soil_water_output
    public :: io_unit_groundwater_storage_output
    public :: io_unit_subsurface_storage_output
    public :: io_unit_surface_storage_output
    public :: io_unit_interception_storage_output
    public :: io_unit_groundwater_flux_output
    public :: io_unit_subsurface_flux_output
    public :: io_unit_surface_flux_output
    public :: io_unit_surface_water_output
    public :: io_unit_runoff_output
    public :: io_unit_water_hru_et_output
    public :: io_unit_potential_open_water_et_output
    integer(int32), parameter :: io_unit_config = 1
    integer(int32), parameter :: io_unit_fixed_parameter = 2
    integer(int32), parameter :: io_unit_calibrated_parameter = 3
    integer(int32), parameter :: io_unit_catchment_data = 4
    integer(int32), parameter :: io_unit_climate_region = 9
    integer(int32), parameter :: io_unit_substitution_flow = 10
    integer(int32), parameter :: io_unit_flood_stage = 14
    integer(int32), parameter :: io_unit_flood_area = 15
    integer(int32), parameter :: io_unit_climatology = 16
    integer(int32), parameter :: io_unit_water_balance_hotstart = 17
    integer(int32), parameter :: io_unit_inertial_hotstart = 18
    integer(int32), parameter :: io_unit_log = 26
    integer(int32), parameter :: io_unit_stage_area = 41
    integer(int32), parameter :: io_unit_face_connection = 42
    integer(int32), parameter :: io_unit_hotstart_list = 46
    integer(int32), parameter :: io_unit_precipitation = 50
    integer(int32), parameter :: io_unit_temperature = 51
    integer(int32), parameter :: io_unit_radiation = 52
    integer(int32), parameter :: io_unit_relative_humidity = 53
    integer(int32), parameter :: io_unit_wind = 54
    integer(int32), parameter :: io_unit_pressure = 55
    integer(int32), parameter :: io_unit_discharge_output = 1973
    integer(int32), parameter :: io_unit_et_output = 1974
    integer(int32), parameter :: io_unit_water_surface_elevation_output = 1975
    integer(int32), parameter :: io_unit_hand_output = 1976
    integer(int32), parameter :: io_unit_total_water_storage_output = 1977
    integer(int32), parameter :: io_unit_flooded_area_output = 1978
    integer(int32), parameter :: io_unit_soil_saturation_output = 1979
    integer(int32), parameter :: io_unit_interception_et_output = 1980
    integer(int32), parameter :: io_unit_soil_vegetation_et_output = 1981
    integer(int32), parameter :: io_unit_open_water_et_output = 1982
    integer(int32), parameter :: io_unit_soil_water_output = 1983
    integer(int32), parameter :: io_unit_groundwater_storage_output = 1984
    integer(int32), parameter :: io_unit_subsurface_storage_output = 1985
    integer(int32), parameter :: io_unit_surface_storage_output = 1986
    integer(int32), parameter :: io_unit_interception_storage_output = 1987
    integer(int32), parameter :: io_unit_groundwater_flux_output = 1988
    integer(int32), parameter :: io_unit_subsurface_flux_output = 1989
    integer(int32), parameter :: io_unit_surface_flux_output = 1990
    integer(int32), parameter :: io_unit_surface_water_output = 1991
    integer(int32), parameter :: io_unit_runoff_output = 1992
    integer(int32), parameter :: io_unit_water_hru_et_output = 1993
    integer(int32), parameter :: io_unit_potential_open_water_et_output = 1994
end module file_units
