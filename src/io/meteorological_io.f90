module meteorological_io

    use, intrinsic :: iso_fortran_env, only: int32
    implicit none
    private
    public :: open_meteorological_inputs, read_climatology, read_meteorological_forcing, &
        & close_meteorological_inputs


contains

    subroutine open_meteorological_inputs( &
        & io, &
        & basin, &
        & weather_options, &
        & weather)
        use configuration_types, only: &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry
        use meteorology_types, only: &
            & meteorological_options, &
            & atmospheric_forcing

        implicit none

        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(in) :: basin
        type(meteorological_options), intent(in) :: weather_options
        type(atmospheric_forcing), intent(in) :: weather

        call manage_meteorological_input_files( &
            & io, &
            & basin, &
            & weather_options, &
            & weather, &
            & 1)
    end subroutine open_meteorological_inputs

    subroutine close_meteorological_inputs( &
        & io, &
        & basin, &
        & weather_options, &
        & weather)
        use configuration_types, only: &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry
        use meteorology_types, only: &
            & meteorological_options, &
            & atmospheric_forcing

        implicit none

        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(in) :: basin
        type(meteorological_options), intent(in) :: weather_options
        type(atmospheric_forcing), intent(in) :: weather

        call manage_meteorological_input_files( &
            & io, &
            & basin, &
            & weather_options, &
            & weather, &
            & 0)
    end subroutine close_meteorological_inputs

    subroutine read_climatology( &
        & io, &
        & basin, &
        & weather)

        use configuration_types, only: &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry
        use meteorology_types, only: &
            & atmospheric_forcing
        use file_units, only: &
            & io_unit_climatology

        implicit none

        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(inout) :: basin
        type(atmospheric_forcing), intent(inout) :: weather

        integer(int32) :: i_catch
        integer(int32) :: i_month
        integer(int32) :: record_index
        integer(int32) :: record_length

        inquire (iolength=record_length) (weather%monthly_air_temperature(i_catch, 1), i_catch=1, basin%catchment_count)
        open (io_unit_climatology, file=io%input_directory//'monthly_climatology.bin', status='old', recl=record_length, &
            & form='UNFORMATTED', access='DIRECT')

        record_index = 1
        do i_month = 1, 12
            read (io_unit_climatology, rec=record_index) (weather%monthly_air_temperature(i_catch, i_month), &
                & i_catch=1, basin%catchment_count)
            record_index = record_index + 1
        end do
        do i_month = 1, 12
            read (io_unit_climatology, rec=record_index) (weather%monthly_relative_humidity(i_catch, i_month), &
                & i_catch=1, basin%catchment_count)
            record_index = record_index + 1
        end do
        do i_month = 1, 12
            read (io_unit_climatology, rec=record_index) (weather%monthly_solar_input(i_catch, i_month), &
                & i_catch=1, basin%catchment_count)
            record_index = record_index + 1
        end do
        do i_month = 1, 12
            read (io_unit_climatology, rec=record_index) (weather%monthly_wind_speed(i_catch, i_month), &
                & i_catch=1, basin%catchment_count)
            record_index = record_index + 1
        end do
        do i_month = 1, 12
            read (io_unit_climatology, rec=record_index) (weather%monthly_air_pressure(i_catch, i_month), &
                & i_catch=1, basin%catchment_count)
            record_index = record_index + 1
        end do

        close (io_unit_climatology)

    end subroutine read_climatology

    subroutine manage_meteorological_input_files( &
        & io, &
        & basin, &
        & weather_options, &
        & weather, &
        & file_action)

        use configuration_types, only: &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry
        use meteorology_types, only: &
            & meteorological_options, &
            & atmospheric_forcing
        use file_units, only: &
            & io_unit_precipitation, &
            & io_unit_pressure, &
            & io_unit_radiation, &
            & io_unit_relative_humidity, &
            & io_unit_temperature, &
            & io_unit_wind

        implicit none

        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(in) :: basin
        type(meteorological_options), intent(in) :: weather_options
        type(atmospheric_forcing), intent(in) :: weather

        integer(int32), intent(in) :: file_action
        integer(int32) :: record_length

        !input met files
        ! Open forcing streams before the timestep loop.
        if (file_action == 1) then
            inquire (iolength=record_length) weather%precipitation(1:basin%catchment_count)

            !input binary file with interpolated rainfall data
            open (io_unit_precipitation, file=io%input_directory//'precipitation.bin', status='old', recl=record_length, &
                & form='UNFORMATTED', access='DIRECT')

            if (weather_options%use_temperature_timeseries == 1) open (io_unit_temperature, file= &
                & io%input_directory//'air_temperature.bin', status='old', recl=record_length, form= &
                & 'UNFORMATTED', access='DIRECT')

            if (weather_options%use_radiation_timeseries == 1) open (io_unit_radiation, file= &
                & io%input_directory//'solar_radiation.bin', status='old', recl=record_length, form= &
                & 'UNFORMATTED', access='DIRECT')

            if (weather_options%use_humidity_timeseries == 1) open (io_unit_relative_humidity, file= &
                & io%input_directory//'relative_humidity.bin', status='old', recl=record_length, &
                & form='UNFORMATTED', access='DIRECT')

            if (weather_options%use_wind_timeseries == 1) open (io_unit_wind, file=io%input_directory//'wind_speed.bin', &
                & status='old', recl=record_length, form='UNFORMATTED', access='DIRECT')

            if (weather_options%use_pressure_timeseries == 1) open (io_unit_pressure, file= &
                & io%input_directory//'air_pressure.bin', status='old', recl=record_length, form= &
                & 'UNFORMATTED', access='DIRECT')

        else
            ! Closing met files
            close (io_unit_precipitation)
            close (io_unit_temperature)
            close (io_unit_radiation)
            close (io_unit_relative_humidity)
            close (io_unit_wind)
            close (io_unit_pressure)

        end if

    end subroutine

    subroutine read_meteorological_forcing( &
        & basin, &
        & weather_options, &
        & weather, &
        & month_number, &
        & record_index)

        use geometry_types, only: &
            & catchment_geometry
        use meteorology_types, only: &
            & meteorological_options, &
            & atmospheric_forcing
        use file_units, only: &
            & io_unit_precipitation, &
            & io_unit_pressure, &
            & io_unit_radiation, &
            & io_unit_relative_humidity, &
            & io_unit_temperature, &
            & io_unit_wind

        implicit none

        type(catchment_geometry), intent(inout) :: basin
        type(meteorological_options), intent(in) :: weather_options
        type(atmospheric_forcing), intent(inout) :: weather

        ! Calendar month
        integer(int32), intent(in) :: month_number
        ! timestep for reading binaries
        integer(int32), intent(in) :: record_index
        integer(int32) :: i_catch

        ! Using vectorized read for monthly climatological data
        if (weather_options%use_temperature_timeseries == 0) weather%air_temperature(:) = weather%monthly_air_temperature(:, &
            & month_number)
        if (weather_options%use_radiation_timeseries == 0) weather%solar_input(:) = weather%monthly_solar_input(:, month_number)
        if (weather_options%use_humidity_timeseries == 0) weather%relative_humidity(:) = weather%monthly_relative_humidity(:, &
            & month_number)
        if (weather_options%use_wind_timeseries == 0) weather%wind_speed(:) = weather%monthly_wind_speed(:, month_number)
        if (weather_options%use_pressure_timeseries == 0) weather%air_pressure(:) = weather%monthly_air_pressure(:, month_number)

        ! Reads precipitation data
        read (io_unit_precipitation, rec=record_index) (weather%precipitation(i_catch), i_catch=1, &
            & basin%catchment_count)

        ! Reads meteorological data at the same time interval of precipitation
        if (weather_options%use_temperature_timeseries == 1) read (io_unit_temperature, rec= &
            & record_index) (weather%air_temperature(i_catch), i_catch=1, &
            & basin%catchment_count)

        if (weather_options%use_radiation_timeseries == 1) read (io_unit_radiation, rec= &
            & record_index) (weather%solar_input(i_catch), i_catch=1, &
            & basin%catchment_count)

        if (weather_options%use_humidity_timeseries == 1) read (io_unit_relative_humidity, rec= &
            & record_index) (weather%relative_humidity(i_catch), i_catch=1, &
            & basin%catchment_count)

        if (weather_options%use_wind_timeseries == 1) read (io_unit_wind, rec= &
            & record_index) (weather%wind_speed(i_catch), i_catch=1, &
            & basin%catchment_count)

        if (weather_options%use_pressure_timeseries == 1) read (io_unit_pressure, rec= &
            & record_index) (weather%air_pressure(i_catch), i_catch=1, &
            & basin%catchment_count)

    end subroutine read_meteorological_forcing

end module meteorological_io
