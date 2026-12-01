module initialization

    implicit none
    private
    public :: prepare_simulation, initialize_state, allocate_domains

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
        use catchment_runoff_routing, only: &
            & calculate_catchment_time_of_concentration
        use meteorological_io, only: &
            & open_meteorological_inputs, &
            & read_climatology
        use reservoir_io, only: &
            & read_substitution_flows
        use river_channel_routing, only: &
            & prepare_routing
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

        associate ( &
            & n_subst => boundaries%substitution_count, &    ! substitution count [1]
            & route_mode => routing_settings%routing_mode, &
            & river_method => river_coefficients%routing_method, &
            & n_inertial => river_coefficients%inertial_catchment_count)    ! inertial catchment count [1]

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
            if (n_subst > 0) call read_substitution_flows( &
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
            if (route_mode == 1) then
                river_method = 1
            else
                river_method = 0
            end if

            n_inertial = sum(river_method)
            ! Test
            if (river_method(1) == 1) then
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
            call prepare_routing( &
                & settings, &
                & basin, &
                & channels, &
                & river_coefficients, &
                & routing_settings)
            write (io_unit_log, *) 'Routing parameters prepared'
            write (*, *) 'Routing parameters prepared'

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
        end associate
    end subroutine prepare_simulation

    subroutine initialize_state( &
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
        use configuration_types, only: &
            & run_settings, &
            & simulation_clock, &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use meteorology_types, only: &
            & atmospheric_forcing
        use land_types, only: &
            & soil_parameters, &
            & catchment_parameters, &
            & soil_state, &
            & canopy_state, &
            & catchment_state
        use river_types, only: &
            & river_parameters, &
            & river_boundaries, &
            & land_river_exchange, &
            & river_state
        use reservoir_types, only: &
            & reservoir_data
        use diagnostics_types, only: &
            & water_diagnostics
        use land_step, only: &
            & initialize_catchment
        use hotstart_io, only: &
            & read_hotstart
        use river_channel_routing, only: &
            & initialize_routing
        use reservoir_io, only: &
            & read_reservoir_data
        use reservoir_operation, only: &
            & prepare_reservoir_coupling, &
            & initialize_reservoir_mapping
        use file_units, only: &
            & io_unit_log

        type(run_settings), intent(in) :: settings
        type(simulation_clock), intent(inout) :: clock
        type(io_settings), intent(inout) :: io
        type(catchment_geometry), intent(inout) :: basin
        type(river_geometry), intent(in) :: channels
        type(atmospheric_forcing), intent(inout) :: weather
        type(soil_parameters), intent(in) :: soil_coefficients
        type(catchment_parameters), intent(in) :: catchment_coefficients
        type(soil_state), intent(inout) :: soil_storage
        type(canopy_state), intent(inout) :: canopy
        type(catchment_state), intent(inout) :: stores
        type(river_parameters), intent(inout) :: river_coefficients
        type(river_boundaries), intent(inout) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(reservoir_data), intent(inout) :: reservoir_inputs
        type(water_diagnostics), intent(inout) :: diagnostics

        ! Check options for reservoir and substitution flows, currently only working with
        ! inertial module
        associate ( &
            & river_method => river_coefficients%routing_method, &
            & n_inertial => river_coefficients%inertial_catchment_count, &    ! inertial catchment count [1]
            & use_res => reservoir_inputs%reservoir_substitution_enabled, &
            & sub_of_catch => basin%catchment_subbasin, &
            & sub_first => settings%first_subbasin, &
            & sub_last => settings%last_subbasin, &
            & res_bc => boundaries%reservoirs, &
            & hot_read => io%hotstart_read_mode)

            if (river_method(1) == 1) then
                call initialize_reservoir_mapping( &
                    & reservoir_inputs)
                !! SIN_RESERV
                if (use_res == 1) then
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

            if (n_inertial > 0) then
                call prepare_reservoir_coupling( &
                    & reservoir_inputs, &
                    & sub_of_catch, &
                    & sub_first, &
                    & sub_last, &
                    & res_bc)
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
                & exchange, &
                & settings%initial_soil_water_fraction)
            call initialize_routing( &
                & basin, &
                & channels, &
                & river_coefficients, &
                & boundaries, &
                & exchange, &
                & hydraulics, &
                & diagnostics)

            ! Restore the selected restart files after scientific initialization.
            if (hot_read == 1) then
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
        end associate
    end subroutine initialize_state

    subroutine allocate_domains( &
        & settings, &
        & io, &
        & basin, &
        & channels, &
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
        & reservoir_inputs, &
        & diagnostics, &
        & routing_settings)
        use configuration_types, only: &
            & run_settings, &
            & io_settings, &
            & allocate_io_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry, &
            & allocate_catchment_geometry, &
            & allocate_river_geometry
        use meteorology_types, only: &
            & atmospheric_forcing, &
            & allocate_atmospheric_forcing
        use land_types, only: &
            & soil_parameters, &
            & vegetation_parameters, &
            & catchment_parameters, &
            & soil_state, &
            & canopy_state, &
            & catchment_state, &
            & allocate_soil_parameters, &
            & allocate_vegetation_parameters, &
            & allocate_catchment_parameters, &
            & allocate_soil_state, &
            & allocate_canopy_state, &
            & allocate_catchment_state
        use river_types, only: &
            & routing_options, &
            & river_parameters, &
            & river_boundaries, &
            & land_river_exchange, &
            & river_state, &
            & allocate_river_parameters, &
            & allocate_river_boundaries, &
            & allocate_land_river_exchange, &
            & allocate_river_state
        use reservoir_types, only: &
            & reservoir_data, &
            & allocate_reservoir_data
        use diagnostics_types, only: &
            & water_diagnostics, &
            & allocate_water_diagnostics

        type(routing_options), intent(in) :: routing_settings
        type(run_settings), intent(inout) :: settings
        type(io_settings), intent(inout) :: io
        type(catchment_geometry), intent(inout) :: basin
        type(river_geometry), intent(inout) :: channels
        type(atmospheric_forcing), intent(inout) :: weather
        type(soil_parameters), intent(inout) :: soil_coefficients
        type(vegetation_parameters), intent(inout) :: vegetation
        type(catchment_parameters), intent(inout) :: catchment_coefficients
        type(soil_state), intent(inout) :: soil_storage
        type(canopy_state), intent(inout) :: canopy
        type(catchment_state), intent(inout) :: stores
        type(river_parameters), intent(inout) :: river_coefficients
        type(river_boundaries), intent(inout) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(reservoir_data), intent(inout) :: reservoir_inputs
        type(water_diagnostics), intent(inout) :: diagnostics

        call allocate_io_settings( &
            & io, &
            & settings%timestep_count)

        call allocate_catchment_geometry( &
            & basin, &
            & basin%catchment_count, &
            & basin%hru_count, &
            & basin%subbasin_count)

        call allocate_river_geometry( &
            & channels, &
            & basin%catchment_count)

        call allocate_atmospheric_forcing( &
            & weather, &
            & basin%catchment_count)

        call allocate_soil_parameters( &
            & soil_coefficients, &
            & basin%hru_count, &
            & basin%subbasin_count)

        call allocate_vegetation_parameters( &
            & vegetation, &
            & basin%climate_region_count, &
            & basin%hru_count)

        call allocate_catchment_parameters( &
            & catchment_coefficients, &
            & basin%catchment_count, &
            & basin%subbasin_count)

        call allocate_soil_state( &
            & soil_storage, &
            & basin%catchment_count, &
            & basin%hru_count)

        call allocate_canopy_state( &
            & canopy, &
            & basin%catchment_count, &
            & basin%hru_count)

        call allocate_catchment_state( &
            & stores, &
            & basin%catchment_count)

        call allocate_river_parameters( &
            & river_coefficients, &
            & basin%catchment_count)

        call allocate_river_boundaries( &
            & boundaries, &
            & basin%catchment_count, &
            & boundaries%substitution_count, &
            & settings%timestep_count)

        call allocate_land_river_exchange( &
            & exchange, &
            & basin%catchment_count)

        call allocate_river_state( &
            & hydraulics, &
            & basin%catchment_count, &
            & routing_settings%muskingum_substep_count)

        call allocate_reservoir_data( &
            & reservoir_inputs, &
            & basin%catchment_count)

        call allocate_water_diagnostics( &
            & diagnostics, &
            & basin%catchment_count, &
            & basin%hru_count)

    end subroutine allocate_domains

end module initialization
