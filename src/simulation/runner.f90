module runner

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: prepare_simulation, run_simulation


contains

    subroutine prepare_simulation( &
        & settings, &
        & io, &
        & basin, &
        & channels, &
        & weather_options, &
        & weather, &
        & soil_coefficients, &
        & vegetation, &
        & catchment_coefficients, &
        & routing_settings, &
        & river_coefficients, &
        & boundaries)
        use catchment, only: &
            & calculate_catchment_time_of_concentration
        use meteorological_io, only: &
            & open_meteorological_inputs, &
            & read_climatology
        use reservoir_io, only: &
            & read_substitution_flows
        use river_inertial, only: &
            & prepare_inertial_routing
        use river_muskingum, only: &
            & calculate_muskingum_cunge_parameters
        use static_input_io, only: &
            & read_catchment_inputs, &
            & read_floodplain_inputs

        use configuration_types, only: &
            & run_settings, &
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
            & catchment_parameters
        use river_types, only: &
            & routing_options, &
            & river_parameters, &
            & river_boundaries
        use file_units, only: &
            & io_unit_log

        implicit none

        type(run_settings), intent(in) :: settings
        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(inout) :: basin
        type(river_geometry), intent(inout) :: channels
        type(meteorological_options), intent(in) :: weather_options
        type(atmospheric_forcing), intent(inout) :: weather
        type(soil_parameters), intent(inout) :: soil_coefficients
        type(vegetation_parameters), intent(inout) :: vegetation
        type(catchment_parameters), intent(inout) :: catchment_coefficients
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(inout) :: river_coefficients
        type(river_boundaries), intent(inout) :: boundaries

        call read_catchment_inputs( &
            & settings, &
            & io, &
            & basin, &
            & channels, &
            & soil_coefficients, &
            & vegetation, &
            & catchment_coefficients, &
            & routing_settings, &
            & river_coefficients)
        if (boundaries%substitution_count > 0) call read_substitution_flows( &
            & settings, &
            & io, &
            & boundaries)
        write (io_unit_log, *) 'Substitution flows loaded'
        call read_climatology( &
            & io, &
            & basin, &
            & weather)
        write (io_unit_log, *) 'Monthly climatology loaded'

        ! Hydrodynamic modeling:
        if (routing_settings%routing_mode == 1) then
            river_coefficients%routing_method = 1
        else
            river_coefficients%routing_method = 0
        end if

        river_coefficients%inertial_catchment_count = sum(river_coefficients%routing_method)
        ! Test
        if (river_coefficients%routing_method(1) == 1) then
            write (*, *) 'Reading Floodplain data...'
            write (io_unit_log, *) 'Reading Floodplain data...'

            ! Read floodplain stage-area data generated during DEM preprocessing.
            call read_floodplain_inputs( &
                & io, &
                & basin, &
                & channels, &
                & routing_settings)
            write (io_unit_log, *) 'FLOODPLAIN READ OK'
        end if

        ! End of subroutines related to input files that are read only once reading and MGB variables
        ! allocation

        write (*, *) 'Calculating river geometry information...'
        write (io_unit_log, *) 'Calculating river geometry information...'
        call calculate_catchment_time_of_concentration( &
            & basin, &
            & catchment_coefficients)
        write (*, *) 'Catchment parameters calculated'
        write (io_unit_log, *) 'Catchment parameters calculated'
        call calculate_muskingum_cunge_parameters( &
            & settings, &
            & basin, &
            & channels, &
            & river_coefficients)
        write (io_unit_log, *) 'Muskingum-Cunge parameters calculated'
        write (*, *) 'Muskingum-Cunge parameters calculated'

        if (river_coefficients%routing_method(1) == 1) then
            call prepare_inertial_routing( &
                & basin, &
                & channels, &
                & river_coefficients)
            write (io_unit_log, *) 'Flood topology loaded'
            write (*, *) 'Flood topology loaded'
            write (io_unit_log, *) 'Floodplain tables built'
            write (*, *) 'Floodplain tables built'
        end if

        ! End of subroutines that calculates Unit-catchments, rivers channels, and floodplains
        ! characteristics

        !  Openning of MGB input files that are read during the simulation
        write (*, *) 'Opening input meteorological files...'
        write (io_unit_log, *) 'Opening input meteorological files...'
        call open_meteorological_inputs( &
            & io, &
            & basin, &
            & weather_options, &
            & weather)

        ! End of openning MGB-IPH main input and output files that are read and written over the
        ! simulation
    end subroutine prepare_simulation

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
        use catchment, only: &
            & initialize_catchment
        use hotstart_io, only: &
            & read_hotstart, &
            & read_hotstart_schedule, &
            & write_hotstart
        use river_inertial, only: &
            & initialize_inertial_routing
        use river_muskingum, only: &
            & initialize_muskingum_cunge_routing
        use meteorological_io, only: &
            & close_meteorological_inputs
        use output_io, only: &
            & close_model_outputs, &
            & open_model_outputs
        use reservoir_io, only: &
            & read_reservoir_data
        use reservoirs, only: &
            & initialize_reservoir_state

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

        type(run_settings), intent(inout) :: settings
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
        type(river_boundaries), intent(in) :: boundaries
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

        ! Check options for reservoir and substitution flows, currently only working with
        ! inertial module
        if (river_coefficients%routing_method(1) == 1) then
            call initialize_reservoir_state( &
                & reservoir_inputs)
            !! SIN_RESERV
            if (reservoir_inputs%reservoir_substitution_enabled == 1) then
                write (*, *) 'READING SUBSTITUTION FLOW DATA'
                !! SIN_RESERV
                call read_reservoir_data( &
                    & settings, &
                    & clock, &
                    & io, &
                    & basin, &
                    & channels, &
                    & river_coefficients, &
                    & reservoir_inputs)
                !! SIN_RESERV
            end if
        end if

        ! Model initial conditions
        write (io_unit_log, *) 'Calling initial conditions...'
        call initialize_catchment( &
            & basin, &
            & weather, &
            & soil_coefficients, &
            & catchment_coefficients, &
            & soil_storage, &
            & canopy, &
            & stores, &
            & exchange)
        call initialize_muskingum_cunge_routing( &
            & basin, &
            & river_coefficients, &
            & boundaries, &
            & exchange, &
            & hydraulics)
        if (river_coefficients%inertial_catchment_count > 0) call initialize_inertial_routing( &
            & basin, &
            & channels, &
            & river_coefficients, &
            & hydraulics, &
            & diagnostics)

        ! Read water-balance and hydraulic state only for inertial routing.
        if (io%hotstart_read_mode == 1) then
            call read_hotstart( &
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

        ! Hotstart output is available only with inertial routing.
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
            & calculate_julian_day, &
            & convert_julian_day_to_calendar
        use catchment, only: &
            & update_catchment
        use hotstart_io, only: &
            & write_hotstart
        use river_inertial, only: &
            & route_inertial_flow
        use meteorological_io, only: &
            & read_meteorological_forcing
        use river_muskingum, only: &
            & route_muskingum_cunge_network
        use output_io, only: &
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
        type(river_boundaries), intent(in) :: boundaries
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
            call update_catchment( &
                & settings, &
                & clock, &
                & basin, &
                & weather_options, &
                & weather, &
                & soil_coefficients, &
                & vegetation, &
                & catchment_coefficients, &
                & soil_storage, &
                & canopy, &
                & stores, &
                & river_coefficients, &
                & boundaries, &
                & exchange, &
                & hydraulics, &
                & diagnostics, &
                & outputs, &
                & et_memory)

            if (river_coefficients%routing_method(1) == 0) then
                call route_muskingum_cunge_network( &
                    & settings, &
                    & basin, &
                    & channels, &
                    & river_coefficients, &
                    & boundaries, &
                    & exchange, &
                    & hydraulics, &
                    & outputs, &
                    & i_step)
            end if

            ! Calculates lateral inflow
            do i_catch = 1, basin%catchment_count
                exchange%catchment_q_current(i_catch) = exchange%groundwater_q(i_catch) + exchange%subsurface_q(i_catch) + &
                    & exchange%surface_q(i_catch)
                !sums surface, subsurface and
            end do

            if (river_coefficients%inertial_catchment_count > 0) then
                call route_inertial_flow( &
                    & settings, &
                    & basin, &
                    & channels, &
                    & routing_settings, &
                    & river_coefficients, &
                    & exchange, &
                    & hydraulics, &
                    & reservoir_inputs, &
                    & diagnostics, &
                    & outputs, &
                    & i_step)
            end if

            ! Store single-precision output records for this timestep.
            do i_catch = 1, basin%catchment_count
                hydraulics%previous_outer_discharge(i_catch) = real(hydraulics%inertial_q(i_catch), real32)
                outputs%q_river_output(i_catch) = hydraulics%previous_outer_discharge(i_catch)
                outputs%water_surface_elevation_output(i_catch) = real(hydraulics%water_surface_elevation(i_catch), real32)
                outputs%total_water_storage_output(i_catch) = real(diagnostics%total_water_storage(i_catch), real32)
                outputs%flooded_area_output(i_catch) = real(hydraulics%current_flooded_area(i_catch), real32)
                outputs%catchment_q_output(i_catch) = real(exchange%catchment_q_current(i_catch), real32)
                river_stage = real(hydraulics%water_surface_elevation(i_catch) - real(river_coefficients%stage_table(1, i_catch), &
                    & real32), real32)
                outputs%hand_output(i_catch) = river_stage - real(channels%bankfull_depth(i_catch), real32)
                outputs%potential_open_water_et_output(i_catch) = real(exchange%potential_open_water_et(i_catch), real32)
            end do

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
