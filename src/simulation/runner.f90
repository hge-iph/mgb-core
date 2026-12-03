module runner

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: prepare_simulation, run_simulation
    public :: prepare_catchment_inputs, prepare_reservoir_inputs, run_hydrology_step

contains

    subroutine prepare_simulation
        use river_muskingum, only: calculate_muskingum_cunge_parameters
        use river_inertial, only: prepare_inertial_routing
        use catchment_balance, only: calculate_catchment_time_of_concentration
        use meteorological_io, only: &
            & open_meteorological_inputs, &
            & read_climatology
        use reservoir_io, only: read_substitution_flows
        use static_input_io, only: read_floodplain_inputs
        use config, only: &
            & inertial_catchment_count, &
            & routing_mode, &
            & io_unit_log, &
            & routing_method, &
            & substitution_count

        implicit none

        call prepare_catchment_inputs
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
        call calculate_muskingum_cunge_parameters
        if (inertial_catchment_count > 0) call prepare_inertial_routing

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
        use river_muskingum, only: initialize_muskingum_cunge_routing
        use river_inertial, only: initialize_inertial_routing
        use catchment_balance, only: initialize_catchment
        use hotstart_io, only: &
            & read_hotstart, &
            & read_hotstart_schedule, &
            & write_hotstart
        use meteorological_io, only: close_meteorological_inputs
        use output_io, only: &
            & close_model_outputs, &
            & open_model_outputs
        use reservoirs, only: initialize_reservoir_state
        use config, only: &
            & io_unit_log, &
            & inertial_catchment_count, &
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
                call prepare_reservoir_inputs
                !! SIN_RESERV
            end if
        end if

        ! Model initial conditions
        write (io_unit_log, *) 'Calling initial conditions...'
        call initialize_catchment
        call initialize_muskingum_cunge_routing
        if (inertial_catchment_count > 0) call initialize_inertial_routing

        ! A configured hotstart overrides initialized state.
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

        ! Write the configured end-of-run hotstart.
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

            call run_hydrology_step( &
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

    subroutine prepare_catchment_inputs
        use static_input_io, only: read_catchment_inputs
        use config, only: &
            & catchment_count, &
            & first_subbasin, &
            & last_subbasin, &
            & routing_mode, &
            & reference_discharge_coefficient, &
            & reference_discharge_exponent
        use attributes, only: &
            & catchment_subbasin, &
            & downstream_catchment, &
            & drainage_area, &
            & river_length, &
            & longest_reach_length
        use parameters, only: &
            & reference_q, &
            & subbasin_outlet_catchment
        integer(int32) :: catchment_id(catchment_count)
        integer(int32) :: i_catch
        integer(int32) :: i_sub
        integer(int32) :: enabled_outlet_index
        real(real32) :: max_enabled_drainage_area

        call read_catchment_inputs( &
            & catchment_id)
        subbasin_outlet_catchment = -999999
        max_enabled_drainage_area = 0.0
        do i_catch = 1, catchment_count
            ! Upstream drainage area is in km2; reference discharge is in m3/s.
            reference_q(i_catch) = reference_discharge_coefficient*drainage_area(i_catch)**reference_discharge_exponent
            ! Define outlet of sub-basins:
            ! Outlet equals catchment of larger ID code.
            i_sub = catchment_subbasin(i_catch)
            if (subbasin_outlet_catchment(i_sub) < &
                & catchment_id(i_catch)) &
                & subbasin_outlet_catchment(i_sub) &
                & = catchment_id(i_catch)

            ! Route catchments in disabled subbasins with the constant-slope outlet condition.
            if ((catchment_subbasin(i_catch) < first_subbasin) .or. &
                & (catchment_subbasin(i_catch) > last_subbasin)) then
                downstream_catchment(i_catch) = -1
            else
                if (drainage_area(i_catch) > max_enabled_drainage_area) then
                    enabled_outlet_index = i_catch
                    max_enabled_drainage_area = drainage_area(i_catch)
                end if
            end if

        end do

        downstream_catchment(enabled_outlet_index) = -1

        write (*, *) ''
        write (*, *) 'Minimun reach lenght set to 2.5 km'
        ! Correct length of main river. Minimum length = 2.5 km:
        do i_catch = 1, catchment_count
            river_length(i_catch) = max(river_length(i_catch), 2.5)
        end do
        ! Correct length of longest tributary:
        write (*, *) 'Minimum tributarie lenght set to 0.001 km'
        do i_catch = 1, catchment_count
            longest_reach_length(i_catch) = max(longest_reach_length(i_catch), 0.001)
        end do

        if (routing_mode == 1) call redistribute_open_water_hrus
        call validate_active_soil_parameters
    end subroutine prepare_catchment_inputs

    subroutine redistribute_open_water_hrus
        use config, only: &
            & catchment_count, &
            & hru_count
        use attributes, only: &
            & catchment_subbasin, &
            & hru_percentage
        use parameters, only: max_soil_water_storage
        integer(int32) :: i_catch
        integer(int32) :: i_sub
        integer(int32) :: i_hru
        integer(int32) :: i_hru_new
        real(real32) :: redistributed_water_hru_percentage
        real(real32) :: redistributed_share

        write (*, *) 'Redistributing the area of HRU water to other uses'
        ! Soil capacity identifies open-water HRUs.
        do i_catch = 1, catchment_count
            i_sub = catchment_subbasin(i_catch)
            redistributed_water_hru_percentage = 0.0
            !HRU loop
            do i_hru = 1, hru_count
                if (max_soil_water_storage(i_sub, i_hru) < 0.001) then
                    if (hru_percentage(i_catch, i_hru) > 99.999) then
                        do i_hru_new = 1, hru_count
                            !HRUs will have the same area
                            hru_percentage(i_catch, i_hru) = 100./real(hru_count, real64)
                        end do
                    end if
                    !Eliminating HRU water
                    redistributed_water_hru_percentage = hru_percentage(i_catch, i_hru)
                    hru_percentage(i_catch, i_hru) = 0.0
                end if
            end do
            ! Redistribute the removed water-HRU fraction among the other HRUs.
            do i_hru = 1, hru_count
                redistributed_share = hru_percentage(i_catch, i_hru)*redistributed_water_hru_percentage
                redistributed_share = redistributed_share/(100. - redistributed_water_hru_percentage)
                hru_percentage(i_catch, i_hru) = hru_percentage(i_catch, i_hru) + redistributed_share
            end do
        end do
    end subroutine redistribute_open_water_hrus

    subroutine validate_active_soil_parameters
        use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
        use config, only: &
            & catchment_count, &
            & hru_count, &
            & first_subbasin, &
            & last_subbasin
        use attributes, only: &
            & catchment_subbasin, &
            & hru_percentage
        use parameters, only: &
            & max_soil_water_storage, &
            & capillary_threshold_fraction
        integer(int32) :: i_catch
        integer(int32) :: i_sub
        integer(int32) :: i_hru

        ! Validate direct WC after redistribution establishes active HRU fractions.
        do i_catch = 1, catchment_count
            i_sub = catchment_subbasin(i_catch)
            if (i_sub < first_subbasin .or. i_sub > last_subbasin) cycle
            do i_hru = 1, hru_count
                if (hru_percentage(i_catch, i_hru) < 0.0001 .or. &
                    & max_soil_water_storage(i_sub, i_hru) <= 0.001) cycle
                if (.not. ieee_is_finite(capillary_threshold_fraction(i_sub, i_hru)) .or. &
                    & capillary_threshold_fraction(i_sub, i_hru) <= 0.0 .or. &
                    & capillary_threshold_fraction(i_sub, i_hru) >= 1.0) then
                    write (*, *) 'Invalid WC at catchment, subbasin, HRU:', i_catch, i_sub, i_hru
                    error stop 'soil.par WC must be finite and in (0,1) for active soil HRUs'
                end if
            end do
        end do

    end subroutine validate_active_soil_parameters

    subroutine prepare_reservoir_inputs
        use config, only: &
            & catchment_count, &
            & reservoir_count, &
            & timestep_count
        use forcing, only: &
            & allocate_reservoir_forcing, &
            & reservoir_outflow
        use parameters, only: reservoir_index_by_catchment
        use reservoir_io, only: &
            & read_reservoir_configuration, &
            & read_reservoir_outflows
        use reservoirs, only: &
            & prepare_reservoir_routing, &
            & initialize_reservoir_series
        integer(int32) :: simulated(reservoir_count)
        integer(int32) :: disable_floodplain(reservoir_count)
        integer(int32) :: lake_count(reservoir_count)
        integer(int32) :: lake_catchments(catchment_count, reservoir_count)

        call allocate_reservoir_forcing( &
            & timestep_count, &
            & reservoir_count)
        reservoir_outflow = -1
        call read_reservoir_configuration( &
            & simulated, &
            & disable_floodplain, &
            & lake_count, &
            & lake_catchments)
        call prepare_reservoir_routing( &
            & simulated, &
            & disable_floodplain, &
            & lake_count, &
            & lake_catchments)
        if (any(reservoir_index_by_catchment > 0)) then
            call read_reservoir_outflows
            call initialize_reservoir_series
        end if
    end subroutine prepare_reservoir_inputs

    subroutine run_hydrology_step( &
        & i_step)
        use catchment_balance, only: update_catchment
        use river_muskingum, only: route_muskingum_cunge_network
        use river_inertial, only: route_inertial_flow
        use config, only: &
            & routing_method, &
            & inertial_catchment_count, &
            & catchment_count
        use state, only: &
            & catchment_q_current, &
            & groundwater_q, &
            & subsurface_q, &
            & surface_q, &
            & previous_outer_discharge, &
            & inertial_q
        integer(int32), intent(in) :: i_step
        integer(int32) :: i_catch

        call update_catchment

        ! Muskingum shifts the previous lateral boundary before the common sum.
        if (routing_method(1) == 0) then
            call route_muskingum_cunge_network( &
                & i_step)
        end if

        ! Calculates lateral inflow
        do i_catch = 1, catchment_count
            catchment_q_current(i_catch) = groundwater_q(i_catch) + subsurface_q(i_catch) + surface_q(i_catch)
        end do

        if (inertial_catchment_count > 0) then
            call route_inertial_flow( &
                & i_step)
        end if
        if (inertial_catchment_count > 0) previous_outer_discharge = real(inertial_q, real32)
    end subroutine run_hydrology_step


end module runner
