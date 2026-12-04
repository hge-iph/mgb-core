module forcing

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    save

    real(real32), allocatable :: monthly_air_temperature(:, :)
    real(real32), allocatable :: monthly_relative_humidity(:, :)
    real(real32), allocatable :: monthly_wind_speed(:, :)
    real(real32), allocatable :: monthly_air_pressure(:, :)
    real(real32), allocatable :: monthly_solar_input(:, :)
    real(real32), allocatable :: climate_station_coordinates(:, :)
    real(real32), allocatable :: previous_air_temperature(:)
    real(real32), allocatable :: air_temperature(:)
    real(real32), allocatable :: relative_humidity(:)
    real(real32), allocatable :: wind_speed(:)
    real(real32), allocatable :: solar_input(:)
    real(real32), allocatable :: air_pressure(:)
    real(real32), allocatable :: precipitation(:)
    real(real32), allocatable :: substituted_q(:, :)

    character(64), allocatable :: assimilation_id(:)
    integer(int32), allocatable :: assimilation_catchment(:)
    integer(int32), allocatable :: assimilation_condition(:)
    integer(int32), allocatable :: assimilation_mode(:)
    integer(int32), allocatable :: assimilation_series_index(:)
    integer(int32), allocatable :: assimilation_series_offset(:)
    integer(int32), allocatable :: assimilation_series_count(:)
    real(real64), allocatable :: assimilation_constant_value(:)
    real(real64), allocatable :: assimilation_series_time(:)
    real(real64), allocatable :: assimilation_series_value(:)
    real(real64), allocatable :: assimilation_proportional_gain(:)

    character(64), allocatable :: boundary_id(:)
    integer(int32), allocatable :: assimilation_index_by_catchment(:)
    integer(int32), allocatable :: outlet_index(:)
    real(real64), allocatable :: outlet_slope(:)
    real(real64), allocatable :: outlet_offset(:)
    integer(int32), allocatable :: boundary_catchment(:)
    integer(int32), allocatable :: boundary_condition(:)
    integer(int32), allocatable :: boundary_mode(:)
    integer(int32), allocatable :: boundary_series_index(:)
    integer(int32), allocatable :: boundary_series_offset(:)
    integer(int32), allocatable :: boundary_series_count(:)
    integer(int32), allocatable :: wind_series_offset(:)
    integer(int32), allocatable :: wind_series_count(:)
    real(real64), allocatable :: boundary_constant_value(:)
    real(real64), allocatable :: boundary_series_time(:)
    real(real64), allocatable :: boundary_series_value(:)
    real(real64), allocatable :: wind_series_time(:)
    real(real64), allocatable :: wind_series_value(:)

contains

    subroutine allocate_forcing( &
        & catchment_count, &
        & substitution_count, &
        & timestep_count)
        integer(int32), intent(in) :: catchment_count
        integer(int32), intent(in) :: substitution_count
        integer(int32), intent(in) :: timestep_count
        allocate (assimilation_index_by_catchment(catchment_count))
        allocate (outlet_index(catchment_count))
        outlet_index = 0
        assimilation_index_by_catchment = 0
        allocate (climate_station_coordinates(catchment_count, 2))
        allocate (monthly_air_temperature(catchment_count, 12))
        allocate (monthly_relative_humidity(catchment_count, 12))
        allocate (monthly_wind_speed(catchment_count, 12))
        allocate (monthly_air_pressure(catchment_count, 12))
        allocate (monthly_solar_input(catchment_count, 12))
        allocate (previous_air_temperature(catchment_count))
        allocate (air_temperature(catchment_count))
        allocate (relative_humidity(catchment_count))
        allocate (wind_speed(catchment_count))
        allocate (solar_input(catchment_count))
        allocate (air_pressure(catchment_count))
        allocate (precipitation(catchment_count))
        allocate (substituted_q(substitution_count, timestep_count))
    end subroutine allocate_forcing

    subroutine deallocate_forcing
        if (allocated(assimilation_index_by_catchment)) deallocate (assimilation_index_by_catchment, outlet_index)

        if (allocated(outlet_slope)) deallocate (outlet_slope)
        if (allocated(outlet_offset)) deallocate (outlet_offset)
        if (allocated(assimilation_proportional_gain)) deallocate (assimilation_proportional_gain)
        if (allocated(assimilation_id)) deallocate (assimilation_id)
        if (allocated(assimilation_catchment)) deallocate (assimilation_catchment)
        if (allocated(assimilation_condition)) deallocate (assimilation_condition)
        if (allocated(assimilation_mode)) deallocate (assimilation_mode)
        if (allocated(assimilation_series_index)) deallocate (assimilation_series_index)
        if (allocated(assimilation_series_offset)) deallocate (assimilation_series_offset)
        if (allocated(assimilation_series_count)) deallocate (assimilation_series_count)
        if (allocated(assimilation_constant_value)) deallocate (assimilation_constant_value)
        if (allocated(assimilation_series_time)) deallocate (assimilation_series_time)
        if (allocated(assimilation_series_value)) deallocate (assimilation_series_value)
        if (allocated(boundary_id)) deallocate (boundary_id)
        if (allocated(boundary_catchment)) deallocate (boundary_catchment)
        if (allocated(boundary_condition)) deallocate (boundary_condition)
        if (allocated(boundary_mode)) deallocate (boundary_mode)
        if (allocated(boundary_series_index)) deallocate (boundary_series_index)
        if (allocated(boundary_series_offset)) deallocate (boundary_series_offset)
        if (allocated(boundary_series_count)) deallocate (boundary_series_count)
        if (allocated(wind_series_offset)) deallocate (wind_series_offset)
        if (allocated(wind_series_count)) deallocate (wind_series_count)
        if (allocated(boundary_constant_value)) deallocate (boundary_constant_value)
        if (allocated(boundary_series_time)) deallocate (boundary_series_time)
        if (allocated(boundary_series_value)) deallocate (boundary_series_value)
        if (allocated(wind_series_time)) deallocate (wind_series_time)
        if (allocated(wind_series_value)) deallocate (wind_series_value)
        if (allocated(substituted_q)) deallocate (substituted_q)
        if (allocated(precipitation)) deallocate (precipitation)
        if (allocated(air_pressure)) deallocate (air_pressure)
        if (allocated(solar_input)) deallocate (solar_input)
        if (allocated(wind_speed)) deallocate (wind_speed)
        if (allocated(relative_humidity)) deallocate (relative_humidity)
        if (allocated(air_temperature)) deallocate (air_temperature)
        if (allocated(previous_air_temperature)) deallocate (previous_air_temperature)
        if (allocated(monthly_solar_input)) deallocate (monthly_solar_input)
        if (allocated(monthly_air_pressure)) deallocate (monthly_air_pressure)
        if (allocated(monthly_wind_speed)) deallocate (monthly_wind_speed)
        if (allocated(monthly_relative_humidity)) deallocate (monthly_relative_humidity)
        if (allocated(monthly_air_temperature)) deallocate (monthly_air_temperature)
        if (allocated(climate_station_coordinates)) deallocate (climate_station_coordinates)
    end subroutine deallocate_forcing

    subroutine allocate_boundary_forcing( &
        & count)
        integer, intent(in) :: count
        if (allocated(outlet_slope)) deallocate (outlet_slope)
        if (allocated(outlet_offset)) deallocate (outlet_offset)
        if (allocated(boundary_id)) deallocate (boundary_id)
        if (allocated(boundary_catchment)) deallocate (boundary_catchment)
        if (allocated(boundary_condition)) deallocate (boundary_condition)
        if (allocated(boundary_mode)) deallocate (boundary_mode)
        if (allocated(boundary_series_index)) deallocate (boundary_series_index)
        if (allocated(boundary_series_offset)) deallocate (boundary_series_offset)
        if (allocated(boundary_series_count)) deallocate (boundary_series_count)
        if (allocated(boundary_constant_value)) deallocate (boundary_constant_value)
        if (allocated(boundary_series_time)) deallocate (boundary_series_time)
        if (allocated(boundary_series_value)) deallocate (boundary_series_value)
        outlet_index = 0
        allocate (outlet_slope(count))
        allocate (outlet_offset(count))
        outlet_offset = 0
        allocate (boundary_id(count))
        allocate (boundary_catchment(count))
        allocate (boundary_condition(count))
        allocate (boundary_mode(count))
        allocate (boundary_series_index(count))
        allocate (boundary_series_offset(count))
        allocate (boundary_series_count(count))
        allocate (boundary_constant_value(count))
        allocate (boundary_series_time(0))
        allocate (boundary_series_value(0))
        boundary_id = ''
        boundary_catchment = 0
        boundary_condition = 0
        boundary_mode = 0
        boundary_series_index = 0
        boundary_series_offset = 0
        boundary_series_count = 0
        boundary_constant_value = 0
        boundary_series_time = 0
        boundary_series_value = 0
    end subroutine allocate_boundary_forcing

    subroutine allocate_assimilation_forcing( &
        & count)
        integer, intent(in) :: count
        if (allocated(assimilation_proportional_gain)) deallocate (assimilation_proportional_gain)
        if (allocated(assimilation_id)) deallocate (assimilation_id)
        if (allocated(assimilation_catchment)) deallocate (assimilation_catchment)
        if (allocated(assimilation_condition)) deallocate (assimilation_condition)
        if (allocated(assimilation_mode)) deallocate (assimilation_mode)
        if (allocated(assimilation_series_index)) deallocate (assimilation_series_index)
        if (allocated(assimilation_series_offset)) deallocate (assimilation_series_offset)
        if (allocated(assimilation_series_count)) deallocate (assimilation_series_count)
        if (allocated(assimilation_constant_value)) deallocate (assimilation_constant_value)
        if (allocated(assimilation_series_time)) deallocate (assimilation_series_time)
        if (allocated(assimilation_series_value)) deallocate (assimilation_series_value)
        assimilation_index_by_catchment = 0
        allocate (assimilation_proportional_gain(count))
        assimilation_proportional_gain = 4
        allocate (assimilation_id(count))
        allocate (assimilation_catchment(count))
        allocate (assimilation_condition(count))
        allocate (assimilation_mode(count))
        allocate (assimilation_series_index(count))
        allocate (assimilation_series_offset(count))
        allocate (assimilation_series_count(count))
        allocate (assimilation_constant_value(count))
        allocate (assimilation_series_time(0))
        allocate (assimilation_series_value(0))
        assimilation_id = ''
        assimilation_catchment = 0
        assimilation_condition = 0
        assimilation_mode = 0
        assimilation_series_index = 0
        assimilation_series_offset = 0
        assimilation_series_count = 0
        assimilation_constant_value = 0
        assimilation_series_time = 0
        assimilation_series_value = 0
    end subroutine allocate_assimilation_forcing

end module forcing
