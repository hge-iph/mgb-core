module runner

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: run_simulation

contains

    subroutine run_simulation( &
        & settings, &
        & clock, &
        & io, &
        & basin, &
        & channels, &
        & weather_options, &
        & weather, &
        & soil_coefficients, &
        & vegetation, &
        & catchment_coefficients, &
        & soil_storage, &
        & canopy, &
        & stores, &
        & routing_settings, &
        & river_coefficients, &
        & boundaries, &
        & exchange, &
        & hydraulics, &
        & reservoir_inputs, &
        & diagnostics, &
        & et_memory)
        use initialization, only: &
            & initialize_state
        use hotstart_io, only: &
            & read_hotstart_schedule, &
            & write_hotstart
        use meteorological_io, only: &
            & close_meteorological_inputs
        use output_io, only: &
            & output_buffers, &
            & allocate_output_buffers, &
            & close_model_outputs, &
            & open_model_outputs

        use configuration_types, only: &
            & run_settings, &
            & simulation_clock, &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use meteorology_types, only: &
            & meteorological_options, &
            & atmospheric_forcing
        use land_types, only: &
            & soil_parameters, &
            & vegetation_parameters, &
            & catchment_parameters, &
            & soil_state, &
            & canopy_state, &
            & catchment_state, &
            & evapotranspiration_memory
        use river_types, only: &
            & routing_options, &
            & river_parameters, &
            & river_boundaries, &
            & land_river_exchange, &
            & river_state
        use reservoir_types, only: &
            & reservoir_data
        use diagnostics_types, only: &
            & water_diagnostics
        use file_units, only: &
            & io_unit_log

        implicit none

        type(run_settings), intent(in) :: settings
        type(simulation_clock), intent(inout) :: clock
        type(io_settings), intent(inout) :: io
        type(catchment_geometry), intent(inout) :: basin
        type(river_geometry), intent(in) :: channels
        type(meteorological_options), intent(in) :: weather_options
        type(atmospheric_forcing), intent(inout) :: weather
        type(soil_parameters), intent(in) :: soil_coefficients
        type(vegetation_parameters), intent(in) :: vegetation
        type(catchment_parameters), intent(in) :: catchment_coefficients
        type(soil_state), intent(inout) :: soil_storage
        type(canopy_state), intent(inout) :: canopy
        type(catchment_state), intent(inout) :: stores
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(inout) :: river_coefficients
        type(river_boundaries), intent(inout) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(reservoir_data), intent(inout) :: reservoir_inputs
        type(water_diagnostics), intent(inout) :: diagnostics
        type(output_buffers) :: outputs
        type(evapotranspiration_memory), intent(inout) :: et_memory

        integer(int32) :: i_step

        associate ( &
            & hot_write => io%hotstart_write_mode)

            call allocate_output_buffers( &
                & outputs, &
                & basin%catchment_count)

            call open_model_outputs( &
                & io, &
                & basin, &
                & outputs)

            call initialize_state( &
                & settings, &
                & clock, &
                & io, &
                & basin, &
                & channels, &
                & weather, &
                & soil_coefficients, &
                & catchment_coefficients, &
                & soil_storage, &
                & canopy, &
                & stores, &
                & river_coefficients, &
                & boundaries, &
                & exchange, &
                & hydraulics, &
                & reservoir_inputs, &
                & diagnostics)

            ! Checks if there are multiple time steps to write initial conditions. Useful for
            ! hindcasting
            if (hot_write == 2) then
                call read_hotstart_schedule( &
                    & settings, &
                    & io)
            end if

            ! Time loop for water balance and routing simulation
            write (io_unit_log, *) 'Running main model routine...'
            call run_timestep_loop( &
                & settings, &
                & clock, &
                & io, &
                & basin, &
                & channels, &
                & weather_options, &
                & weather, &
                & soil_coefficients, &
                & vegetation, &
                & catchment_coefficients, &
                & soil_storage, &
                & canopy, &
                & stores, &
                & routing_settings, &
                & river_coefficients, &
                & boundaries, &
                & exchange, &
                & hydraulics, &
                & reservoir_inputs, &
                & diagnostics, &
                & outputs, &
                & et_memory, &
                & i_step)

            ! Write the configured end-of-run restart files.
            if (hot_write == 1 .or. hot_write == 3) then
                !for the end of MGB simulation (to allow starting the model n time step after)
                hot_write = 1
                call write_hotstart( &
                    & clock, &
                    & io, &
                    & basin, &
                    & weather, &
                    & soil_storage, &
                    & canopy, &
                    & stores, &
                    & river_coefficients, &
                    & exchange, &
                    & hydraulics)
            end if

            call close_model_outputs( &
                & io, &
                & basin, &
                & outputs)
            call close_meteorological_inputs( &
                & io, &
                & basin, &
                & weather_options, &
                & weather)
        end associate
    end subroutine run_simulation

    subroutine run_timestep_loop( &
        & settings, &
        & clock, &
        & io, &
        & basin, &
        & channels, &
        & weather_options, &
        & weather, &
        & soil_coefficients, &
        & vegetation, &
        & catchment_coefficients, &
        & soil_storage, &
        & canopy, &
        & stores, &
        & routing_settings, &
        & river_coefficients, &
        & boundaries, &
        & exchange, &
        & hydraulics, &
        & reservoir_inputs, &
        & diagnostics, &
        & outputs, &
        & et_memory, &
        & i_step)
        use date_time, only: &
            & calculate_integer_julian_day, &
            & calculate_julian_day, &
            & convert_julian_day_to_calendar
        use advance, only: &
            & advance_one_step
        use hotstart_io, only: &
            & write_hotstart
        use meteorological_io, only: &
            & read_meteorological_forcing
        use output_io, only: &
            & output_buffers, &
            & pack_model_outputs, &
            & write_model_outputs

        use configuration_types, only: &
            & run_settings, &
            & simulation_clock, &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use meteorology_types, only: &
            & meteorological_options, &
            & atmospheric_forcing
        use land_types, only: &
            & soil_parameters, &
            & vegetation_parameters, &
            & catchment_parameters, &
            & soil_state, &
            & canopy_state, &
            & catchment_state, &
            & evapotranspiration_memory
        use river_types, only: &
            & routing_options, &
            & river_parameters, &
            & river_boundaries, &
            & land_river_exchange, &
            & river_state
        use reservoir_types, only: &
            & reservoir_data
        use diagnostics_types, only: &
            & water_diagnostics

        implicit none

        type(run_settings), intent(in) :: settings
        type(simulation_clock), intent(inout) :: clock
        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(meteorological_options), intent(in) :: weather_options
        type(atmospheric_forcing), intent(inout) :: weather
        type(soil_parameters), intent(in) :: soil_coefficients
        type(vegetation_parameters), intent(in) :: vegetation
        type(catchment_parameters), intent(in) :: catchment_coefficients
        type(soil_state), intent(inout) :: soil_storage
        type(canopy_state), intent(inout) :: canopy
        type(catchment_state), intent(inout) :: stores
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(in) :: river_coefficients
        type(river_boundaries), intent(inout) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(reservoir_data), intent(in) :: reservoir_inputs
        type(water_diagnostics), intent(inout) :: diagnostics
        type(output_buffers), intent(inout) :: outputs
        type(evapotranspiration_memory), intent(inout) :: et_memory

        integer(int32), intent(out) :: i_step
        real(real32) :: maximum_domain_q
        real(real32) :: completion_percentage
        ! Current statistics

        associate ( &
            & n_steps => settings%timestep_count, &     ! timestep count [1]
            & dt_model => settings%model_timestep, &    ! model timestep [s]
            & hot_write => io%hotstart_write_mode, &
            & jday => clock%julian_day, &
            & year => clock%year, &
            & month => clock%month, &
            & day => clock%day, &
            & hour => clock%hour, &
            & minute => clock%minute, &
            & doy => clock%day_of_year, &    ! day of year [1]
            & q_out => hydraulics%outgoing_q_current, &    ! outgoing discharge current [m3/s]
            & t_air_prev => weather%previous_air_temperature, &    ! previous air temperature [deg C]
            & t_air => weather%air_temperature)                    ! air temperature [deg C]

            write (*, *) ' IT         Date       Max flow (m3/s)%Complete'

            ! Initialize model time step
            i_step = 0

            do while (i_step < n_steps)

                ! Advance time
                i_step = i_step + 1

                if (hot_write == 2 .or. hot_write == 3) then
                    call write_hotstart( &
                        & clock, &
                        & io, &
                        & basin, &
                        & weather, &
                        & soil_storage, &
                        & canopy, &
                        & stores, &
                        & river_coefficients, &
                        & exchange, &
                        & hydraulics)
                end if

                ! compute calendar date
                call convert_julian_day_to_calendar( &
                    & jday, &
                    & year, &
                    & month, &
                    & day, &
                    & hour, &
                    & minute)

                doy = calculate_integer_julian_day(year, month, day) - calculate_integer_julian_day(year, 1, 1) + 1

                ! Get simulation statistics
                maximum_domain_q = maxval(q_out)
                ! Maximum flow for the entire model domain
                completion_percentage = (100.*real(i_step, real32)/real(n_steps, real32))
                !%of simulation completion
                write (*, &
                    & '(i5,"    ",i4,"-",i2.2,"-",i2.2," ",i2.2,":",i2.2,"  ",f10.1,"      ",f6.2,"%")') &
                    & i_step, year, month, day, hour, minute, &
                    & maximum_domain_q, completion_percentage

                ! Reads climate data
                t_air_prev = t_air
                call read_meteorological_forcing( &
                    & basin, &
                    & weather_options, &
                    & weather, &
                    & month, &
                    & i_step)
                ! Read rainfall and other met variables

                ! Perform vertical water balance
                call advance_one_step( &
                    & settings, &
                    & clock, &
                    & basin, &
                    & channels, &
                    & weather_options, &
                    & weather, &
                    & soil_coefficients, &
                    & vegetation, &
                    & catchment_coefficients, &
                    & soil_storage, &
                    & canopy, &
                    & stores, &
                    & routing_settings, &
                    & river_coefficients, &
                    & boundaries, &
                    & exchange, &
                    & hydraulics, &
                    & reservoir_inputs, &
                    & diagnostics, &
                    & et_memory, &
                    & i_step)

                ! Store single-precision output records for this timestep.
                call pack_model_outputs( &
                    & basin, &
                    & channels, &
                    & river_coefficients, &
                    & exchange, &
                    & hydraulics, &
                    & diagnostics, &
                    & outputs)
                call write_model_outputs( &
                    & io, &
                    & basin, &
                    & outputs, &
                    & i_step)

                ! Advance Julian date for next time step
                jday = calculate_julian_day(year, month, day, hour, minute) + (real(dt_model, real64)/86400.0_real64)

            end do
            !End time loop
        end associate
    end subroutine run_timestep_loop

end module runner
