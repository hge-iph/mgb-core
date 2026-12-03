module runner

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: prepare_simulation, run_simulation

contains

    subroutine prepare_simulation
        use channel_routing, only: prepare_routing
        use catchment, only: calculate_catchment_time_of_concentration
        use meteorological_io, only: &
            & open_meteorological_inputs, &
            & read_climatology
        use reservoir_io, only: read_substitution_flows
        use static_input_io, only: &
            & read_catchment_inputs, &
            & read_floodplain_inputs
        use config, only: &
            & inertial_catchment_count, &
            & routing_mode, &
            & io_unit_log, &
            & routing_method, &
            & substitution_count

        implicit none

        call read_catchment_inputs
        if (substitution_count > 0) call read_substitution_flows
        write (io_unit_log, *) 'Substitution flows loaded'
        call read_climatology
        write (io_unit_log, *) 'Monthly climatology loaded'

        ! Hydrodynamic modeling:
        if (routing_mode == 1) then
            routing_method = 1
        else
            routing_method = 0
        end if

        inertial_catchment_count = sum(routing_method)
        ! Test
        if (routing_method(1) == 1) then
            write (*, *) 'Reading Floodplain data...'
            write (io_unit_log, *) 'Reading Floodplain data...'

            ! Read floodplain stage-area data generated during DEM preprocessing.
            call read_floodplain_inputs
            write (io_unit_log, *) 'FLOODPLAIN READ OK'
        end if

        ! End of subroutines related to input files that are read only once reading and MGB variables
        ! allocation

        write (*, *) 'Calculating river geometry information...'
        write (io_unit_log, *) 'Calculating river geometry information...'
        call calculate_catchment_time_of_concentration
        write (*, *) 'Catchment parameters calculated'
        write (io_unit_log, *) 'Catchment parameters calculated'
        call prepare_routing

        ! End of subroutines that calculates Unit-catchments, rivers channels, and floodplains
        ! characteristics

        !  Openning of MGB input files that are read during the simulation
        write (*, *) 'Opening input meteorological files...'
        write (io_unit_log, *) 'Opening input meteorological files...'
        call open_meteorological_inputs

        ! End of openning MGB-IPH main input and output files that are read and written over the
        ! simulation
    end subroutine prepare_simulation

    subroutine run_simulation
        use channel_routing, only: initialize_routing
        use catchment, only: initialize_catchment
        use hotstart_io, only: &
            & read_hotstart, &
            & read_hotstart_schedule, &
            & write_hotstart
        use meteorological_io, only: close_meteorological_inputs
        use output_io, only: &
            & close_model_outputs, &
            & open_model_outputs
        use reservoir_io, only: read_reservoir_data
        use reservoirs, only: initialize_reservoir_state
        use config, only: &
            & io_unit_log, &
            & hotstart_read_mode, &
            & reservoir_substitution_enabled, &
            & routing_method, &
            & hotstart_write_mode

        implicit none
        integer(int32) :: i_step

        call open_model_outputs

        ! Check options for reservoir and substitution flows, currently only working with
        ! inertial module
        if (routing_method(1) == 1) then
            call initialize_reservoir_state
            !! SIN_RESERV
            if (reservoir_substitution_enabled == 1) then
                write (*, *) 'READING SUBSTITUTION FLOW DATA'
                !! SIN_RESERV
                call read_reservoir_data
                !! SIN_RESERV
            end if
        end if

        ! Model initial conditions
        write (io_unit_log, *) 'Calling initial conditions...'
        call initialize_catchment
        call initialize_routing

        ! Read water-balance and hydraulic state only for inertial routing.
        if (hotstart_read_mode == 1) then
            call read_hotstart
        end if

        ! Checks if there are multiple time steps to write initial conditions. Useful for
        ! hindcasting
        if (hotstart_write_mode == 2) then
            call read_hotstart_schedule
        end if

        ! Time loop for water balance and routing simulation
        write (io_unit_log, *) 'Running main model routine...'
        call run_timestep_loop( &
            & i_step)

        ! Hotstart output is available only with inertial routing.
        if (hotstart_write_mode == 1 .or. hotstart_write_mode == 3) then
            !for the end of MGB simulation (to allow starting the model n time step after)
            hotstart_write_mode = 1
            call write_hotstart
        end if

        call close_model_outputs
        call close_meteorological_inputs

        return

    end

    subroutine run_timestep_loop( &
        & i_step)
        use date_time, only: &
            & calculate_julian_day, &
            & convert_julian_day_to_calendar
        use coupling, only: advance_hydrology
        use hotstart_io, only: write_hotstart
        use meteorological_io, only: read_meteorological_forcing
        use output_io, only: &
            & pack_model_outputs, &
            & write_model_outputs
        use config, only: &
            & model_timestep, &
            & timestep_count, &
            & hotstart_write_mode
        use forcing, only: &
            & air_temperature, &
            & previous_air_temperature
        use state, only: &
            & day, &
            & hour, &
            & julian_day, &
            & minute, &
            & month, &
            & outgoing_q_current, &
            & year

        implicit none
        integer(int32), intent(out) :: i_step
        real(real32) :: maximum_domain_q
        real(real32) :: completion_percentage
        ! Current statistics

        write (*, *) ' IT         Date       Max flow (m3/s)   % Complete'

        ! Initialize model time step
        i_step = 0

        do while (i_step < timestep_count)

            ! Advance time
            i_step = i_step + 1

            if (hotstart_write_mode == 2 .or. hotstart_write_mode == 3) then
                call write_hotstart
            end if

            ! compute calendar date
            call convert_julian_day_to_calendar( &
                & julian_day, &
                & year, &
                & month, &
                & day, &
                & hour, &
                & minute)

            ! Get simulation statistics
            maximum_domain_q = maxval(outgoing_q_current)
            ! Maximum flow for the entire model domain
            completion_percentage = (100.*real(i_step, real32)/real(timestep_count, real32))
            !% of simulation completion
            write (*, &
            & '(i5,"    ",i4,"-",i2.2,"-",i2.2," ",i2.2,":",i2.2,"  ",f10.1,"      ",f6.2," %")') &
                & i_step, year, month, day, hour, minute, &
                & maximum_domain_q, completion_percentage

            ! Reads climate data
            previous_air_temperature = air_temperature
            call read_meteorological_forcing( &
                & month, &
                & i_step)
            ! Read rainfall and other met variables

            call advance_hydrology( &
                & i_step)

            call pack_model_outputs
            call write_model_outputs( &
                & i_step)

            ! Advance Julian date for next time step
            julian_day = calculate_julian_day(year, month, day, hour, minute) + (real(model_timestep, real64)/86400.0_real64)

        end do
        !End time loop

        return
    end subroutine run_timestep_loop

end module runner
