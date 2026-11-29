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
        & outputs, &
        & et_memory)
        use initialization, only: &
            & initialize_state
        use hotstart_io, only: &
            & read_hotstart_schedule, &
            & write_hotstart
        use meteorological_io, only: &
            & close_meteorological_inputs
        use output_io, only: &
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
            & water_diagnostics, &
            & output_buffers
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
        type(output_buffers), intent(inout) :: outputs
        type(evapotranspiration_memory), intent(inout) :: et_memory

        integer(int32) :: i_step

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
        if (io%hotstart_write_mode == 2) then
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
        if (io%hotstart_write_mode == 1 .or. io%hotstart_write_mode == 3) then
            !for the end of MGB simulation (to allow starting the model n time step after)
            io%hotstart_write_mode = 1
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

        return

    end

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
        use coupled_step, only: &
            & advance_coupled_step
        use hotstart_io, only: &
            & write_hotstart
        use meteorological_io, only: &
            & read_meteorological_forcing
        use output_io, only: &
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
            & water_diagnostics, &
            & output_buffers

        implicit none

        type(run_settings), intent(in) :: settings
        type(simulation_clock), intent(inout) :: clock
        type(io_settings), intent(in) :: io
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
        type(river_parameters), intent(in) :: river_coefficients
        type(river_boundaries), intent(inout) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(reservoir_data), intent(in) :: reservoir_inputs
        type(water_diagnostics), intent(inout) :: diagnostics
        type(output_buffers), intent(inout) :: outputs
        type(evapotranspiration_memory), intent(inout) :: et_memory

        integer(int32), intent(out) :: i_step
        integer(int32) :: i_catch
        real(real32) :: maximum_domain_q
        real(real32) :: completion_percentage
        real(real32) :: river_stage
        ! Current statistics

        write (*, *) ' IT         Date       Max flow (m3/s)%Complete'

        ! Initialize model time step
        i_step = 0

        do while (i_step < settings%timestep_count)

            ! Advance time
            i_step = i_step + 1

            if (io%hotstart_write_mode == 2 .or. io%hotstart_write_mode == 3) then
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
                & clock%julian_day, &
                & clock%year, &
                & clock%month, &
                & clock%day, &
                & clock%hour, &
                & clock%minute)

            clock%day_of_year = calculate_integer_julian_day(clock%year, clock%month, clock%day) - &
                & calculate_integer_julian_day(clock%year, 1, 1) + 1

            ! Get simulation statistics
            maximum_domain_q = maxval(hydraulics%outgoing_q_current)
            ! Maximum flow for the entire model domain
            completion_percentage = (100.*real(i_step, real32)/real(settings%timestep_count, real32))
            !%of simulation completion
            write (*, &
                & '(i5,"    ",i4,"-",i2.2,"-",i2.2," ",i2.2,":",i2.2,"  ",f10.1,"      ",f6.2,"%")') &
                & i_step, clock%year, clock%month, clock%day, clock%hour, clock%minute, &
                & maximum_domain_q, completion_percentage

            ! Reads climate data
            weather%previous_air_temperature = weather%air_temperature
            call read_meteorological_forcing( &
                & basin, &
                & weather_options, &
                & weather, &
                & clock%month, &
                & i_step)
            ! Read rainfall and other met variables

            ! Perform vertical water balance
            call advance_coupled_step( &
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
                & outputs, &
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
            clock%julian_day = calculate_julian_day(clock%year, clock%month, clock%day, clock%hour, clock%minute) + &
                & (real(settings%model_timestep, real64)/86400.0_real64)

        end do
        !End time loop

        return
    end subroutine run_timestep_loop

end module runner
