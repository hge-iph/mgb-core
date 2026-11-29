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
        type(catchment_geometry), intent(in) :: basin
        type(atmospheric_forcing), intent(inout) :: weather

        integer(int32) :: i_catch
        integer(int32) :: i_month
        integer(int32) :: record_index
        integer(int32) :: record_length

        associate ( &
            & t_month => weather%monthly_air_temperature, &       ! monthly air temperature [deg C]
            & rh_month => weather%monthly_relative_humidity, &    ! monthly relative humidity [%]
            & solar_month => weather%monthly_solar_input, &       ! solar forcing [h, %, or MJ/m2/day]
            & u_month => weather%monthly_wind_speed, &            ! monthly wind speed [m/s]
            & p_month => weather%monthly_air_pressure, &          ! monthly air pressure [kPa]
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & in_dir => io%input_directory)

            inquire (iolength=record_length) (t_month(i_catch, 1), i_catch=1, n_catch)
            open (io_unit_climatology, file=in_dir//'monthly_climatology.bin', status='old', recl=record_length, &
                & form='UNFORMATTED', access='DIRECT')

            record_index = 1
            do i_month = 1, 12
                read (io_unit_climatology, rec=record_index) (t_month(i_catch, i_month), &
                    & i_catch=1, n_catch)
                record_index = record_index + 1
            end do
            do i_month = 1, 12
                read (io_unit_climatology, rec=record_index) (rh_month(i_catch, i_month), &
                    & i_catch=1, n_catch)
                record_index = record_index + 1
            end do
            do i_month = 1, 12
                read (io_unit_climatology, rec=record_index) (solar_month(i_catch, i_month), &
                    & i_catch=1, n_catch)
                record_index = record_index + 1
            end do
            do i_month = 1, 12
                read (io_unit_climatology, rec=record_index) (u_month(i_catch, i_month), &
                    & i_catch=1, n_catch)
                record_index = record_index + 1
            end do
            do i_month = 1, 12
                read (io_unit_climatology, rec=record_index) (p_month(i_catch, i_month), &
                    & i_catch=1, n_catch)
                record_index = record_index + 1
            end do

            close (io_unit_climatology)
        end associate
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
        associate ( &
            & p_rain => weather%precipitation, &    ! precipitation [mm/step]
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & in_dir => io%input_directory, &
            & use_t_series => weather_options%use_temperature_timeseries, &
            & use_rad_series => weather_options%use_radiation_timeseries, &
            & use_rh_series => weather_options%use_humidity_timeseries, &
            & use_u_series => weather_options%use_wind_timeseries, &
            & use_p_series => weather_options%use_pressure_timeseries)

            if (file_action == 1) then
                inquire (iolength=record_length) p_rain(1:n_catch)

                !input binary file with interpolated rainfall data
                open (io_unit_precipitation, file=in_dir//'precipitation.bin', status='old', recl=record_length, &
                    & form='UNFORMATTED', access='DIRECT')

                if (use_t_series == 1) open (io_unit_temperature, file= &
                    & in_dir//'air_temperature.bin', status='old', recl=record_length, form= &
                    & 'UNFORMATTED', access='DIRECT')

                if (use_rad_series == 1) open (io_unit_radiation, file= &
                    & in_dir//'solar_radiation.bin', status='old', recl=record_length, form= &
                    & 'UNFORMATTED', access='DIRECT')

                if (use_rh_series == 1) open (io_unit_relative_humidity, file= &
                    & in_dir//'relative_humidity.bin', status='old', recl=record_length, &
                    & form='UNFORMATTED', access='DIRECT')

                if (use_u_series == 1) open (io_unit_wind, file=in_dir//'wind_speed.bin', &
                    & status='old', recl=record_length, form='UNFORMATTED', access='DIRECT')

                if (use_p_series == 1) open (io_unit_pressure, file= &
                    & in_dir//'air_pressure.bin', status='old', recl=record_length, form= &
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
        end associate
    end subroutine manage_meteorological_input_files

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

        type(catchment_geometry), intent(in) :: basin
        type(meteorological_options), intent(in) :: weather_options
        type(atmospheric_forcing), intent(inout) :: weather

        ! Calendar month
        integer(int32), intent(in) :: month_number
        ! timestep for reading binaries
        integer(int32), intent(in) :: record_index
        integer(int32) :: i_catch

        ! Using vectorized read for monthly climatological data
        associate ( &
            & use_t_series => weather_options%use_temperature_timeseries, &
            & use_rad_series => weather_options%use_radiation_timeseries, &
            & use_rh_series => weather_options%use_humidity_timeseries, &
            & use_u_series => weather_options%use_wind_timeseries, &
            & use_p_series => weather_options%use_pressure_timeseries, &
            & t_air => weather%air_temperature, &                 ! air temperature [deg C]
            & t_month => weather%monthly_air_temperature, &       ! monthly air temperature [deg C]
            & solar => weather%solar_input, &                     ! solar forcing [h, %, or MJ/m2/day]
            & solar_month => weather%monthly_solar_input, &       ! solar forcing [h, %, or MJ/m2/day]
            & rh_air => weather%relative_humidity, &              ! relative humidity [%]
            & rh_month => weather%monthly_relative_humidity, &    ! monthly relative humidity [%]
            & u_air => weather%wind_speed, &                      ! wind speed [m/s]
            & u_month => weather%monthly_wind_speed, &            ! monthly wind speed [m/s]
            & p_air => weather%air_pressure, &                    ! air pressure [kPa]
            & p_month => weather%monthly_air_pressure, &          ! monthly air pressure [kPa]
            & p_rain => weather%precipitation, &                  ! precipitation [mm/step]
            & n_catch => basin%catchment_count)    ! catchment count [1]

            if (use_t_series == 0) t_air(:) = t_month(:, &
                & month_number)
            if (use_rad_series == 0) solar(:) = solar_month(:, month_number)
            if (use_rh_series == 0) rh_air(:) = rh_month(:, &
                & month_number)
            if (use_u_series == 0) u_air(:) = u_month(:, month_number)
            if (use_p_series == 0) p_air(:) = p_month(:, month_number)

            ! Reads precipitation data
            read (io_unit_precipitation, rec=record_index) (p_rain(i_catch), i_catch=1, &
                & n_catch)

            ! Reads meteorological data at the same time interval of precipitation
            if (use_t_series == 1) read (io_unit_temperature, rec= &
                & record_index) (t_air(i_catch), i_catch=1, &
                & n_catch)

            if (use_rad_series == 1) read (io_unit_radiation, rec= &
                & record_index) (solar(i_catch), i_catch=1, &
                & n_catch)

            if (use_rh_series == 1) read (io_unit_relative_humidity, rec= &
                & record_index) (rh_air(i_catch), i_catch=1, &
                & n_catch)

            if (use_u_series == 1) read (io_unit_wind, rec= &
                & record_index) (u_air(i_catch), i_catch=1, &
                & n_catch)

            if (use_p_series == 1) read (io_unit_pressure, rec= &
                & record_index) (p_air(i_catch), i_catch=1, &
                & n_catch)
        end associate
    end subroutine read_meteorological_forcing

end module meteorological_io
