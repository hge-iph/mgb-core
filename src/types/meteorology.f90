module meteorology_types

    use configuration_types, only: &
        & max_hru_count, &
        & max_subbasin_count, &
        & max_muskingum_reach_count
    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: meteorological_options
    public :: atmospheric_forcing

    type :: meteorological_options
        integer(int32)  :: use_temperature_timeseries = 0
        integer(int32)  :: use_radiation_timeseries = 0
        integer(int32)  :: use_humidity_timeseries = 0
        integer(int32)  :: use_wind_timeseries = 0
        integer(int32)  :: use_pressure_timeseries = 0
        integer(int32)  :: monthly_radiation_option = 0
    end type meteorological_options
    public :: allocate_atmospheric_forcing

    type :: atmospheric_forcing
        real(real32), allocatable  :: monthly_air_temperature(:, :)
        real(real32), allocatable  :: monthly_relative_humidity(:, :)
        real(real32), allocatable  :: monthly_wind_speed(:, :)
        real(real32), allocatable  :: monthly_air_pressure(:, :)
        real(real32), allocatable  :: monthly_solar_input(:, :)
        real(real32), allocatable  :: climate_station_coordinates(:, :)
        real(real32), allocatable  :: previous_air_temperature(:)
        real(real32), allocatable  :: air_temperature(:)
        real(real32), allocatable  :: relative_humidity(:)
        real(real32), allocatable  :: wind_speed(:)
        real(real32), allocatable  :: solar_input(:)
        real(real32), allocatable  :: air_pressure(:)
        real(real32), allocatable  :: precipitation(:)
    end type atmospheric_forcing


contains

    subroutine allocate_atmospheric_forcing( &
        & data, &
        & catchment_count)

        type(atmospheric_forcing), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count

        allocate (data%climate_station_coordinates(catchment_count, 2))
        allocate (data%monthly_air_temperature(catchment_count, 12))
        allocate (data%monthly_relative_humidity(catchment_count, 12))
        allocate (data%monthly_wind_speed(catchment_count, 12))
        allocate (data%monthly_air_pressure(catchment_count, 12))
        allocate (data%monthly_solar_input(catchment_count, 12))
        allocate (data%previous_air_temperature(catchment_count))
        allocate (data%air_temperature(catchment_count))
        allocate (data%relative_humidity(catchment_count))
        allocate (data%wind_speed(catchment_count))
        allocate (data%solar_input(catchment_count))
        allocate (data%air_pressure(catchment_count))
        allocate (data%precipitation(catchment_count))
    end subroutine allocate_atmospheric_forcing

end module meteorology_types
