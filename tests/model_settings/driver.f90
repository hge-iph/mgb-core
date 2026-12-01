! Synthetic one-catchment runs through the public production interfaces.
program model_settings_driver
    use, intrinsic :: iso_fortran_env, only: real64
    use config
    use attributes
    use parameters
    use state
    use forcing
    use configuration_io, only: read_model_configuration
    use static_input_io, only: read_catchment_inputs
    use catchment, only: initialize_catchment, update_catchment
    use river_muskingum, only: calculate_muskingum_cunge_parameters, &
        & initialize_muskingum_cunge_routing, route_muskingum_cunge_network
    use hotstart_io, only: read_hotstart
    use river_inertial, only: route_inertial_flow
    implicit none
    character(30) :: mode
    real(real64) :: initial_water
    real(real64) :: river_volume
    character(40) :: volume_argument
    call get_command_argument(1, mode)
    input_directory = './input/'
    hotstart_input_directory = './hotstart/'
    call read_model_configuration
    if (mode == 'config') stop
    substitution_count = 0
    call allocate_config(catchment_count, timestep_count)
    call allocate_attributes(catchment_count, hru_count)
    call allocate_parameters(catchment_count, subbasin_count, hru_count, climate_region_count, &
        & max_hru_count, max_subbasin_count, max_muskingum_reach_count)
    call allocate_state(catchment_count, hru_count, max_muskingum_reach_count, muskingum_substep_count)
    call allocate_forcing(catchment_count, substitution_count, timestep_count)
    open (io_unit_log, file='model.log')
    call read_catchment_inputs
    if (mode == 'static') then
        write (*, '(*(g0,1x))') 'RESULT', reference_q(1), surface_resistance(1,1,1)
        stop
    end if
    substitution_enabled = 0
    time_of_concentration = 1000000.0
    call initialize_catchment
    initial_water = soil_water_storage(1,1)
    muskingum_reach_count = 0
    if (mode == 'routing') call calculate_muskingum_cunge_parameters
    call initialize_muskingum_cunge_routing
    groundwater_routing_volume = 0.0
    subsurface_routing_volume = 0.0
    surface_routing_volume = 0.0
    if (mode == 'restart') then
        call read_hotstart
        write (*, '(*(g0,1x))') 'RESULT', initial_water, soil_water_storage(1,1)
        stop
    end if
    if (mode == 'routing') then
        groundwater_q = groundwater_q + 1.0
        call route_muskingum_cunge_network(1)
        write (*, '(a,6(es25.16,1x))') 'RESULT', real(muskingum_timestep(1),real64), &
            & real(muskingum_reach_count(1),real64), real(size(incoming_q_boundary,2),real64), incoming_q_boundary(1,1), &
            & incoming_q_boundary(1,muskingum_substep_count+1), outgoing_q_current(1)
        stop
    end if
    air_temperature = 25.0
    previous_air_temperature = 25.0
    air_pressure = 101.3
    relative_humidity = 50.0
    wind_speed = 2.0
    solar_input = 20.0
    precipitation = 10.0
    current_flooded_area = 0.5
    if (mode == 'dry') precipitation = 0.0
    if (mode == 'flood' .or. mode == 'coupled') routing_method = 1
    call update_catchment
    if (mode == 'coupled') then
        call get_command_argument(2, volume_argument)
        read (volume_argument, *) river_volume
        ! A flat, closed one-catchment river: one substep isolates the exchange.
        courant_alpha = 1000.0
        face_count = 0
        reservoir_index_by_catchment = 0
        routing_downstream_catchment = -1
        upstream_topology = 0
        inertial_q = 0.0
        neighbor_q = 0.0
        previous_water_volume = river_volume
        current_water_volume = river_volume
        water_depth = river_volume/500000.0
        bankfull_depth = water_depth
        floodplain_point_count = 1
        stage_table(:,1) = 0.0
        stage_table(2,1) = 1.0
        stage_table(3,1) = 2.0
        volume_table(:,1) = 0.0
        volume_table(2,1) = 500000.0
        volume_table(3,1) = 1000000.0
        area_table = 0.5
        stage_table_index = 1
        precipitation = 0.0
        potential_open_water_et = 0.0
        catchment_q_current = 0.0
        call route_inertial_flow(1)
        write (*, '(a,3(es25.16,1x))') 'RESULT', &
            & floodplain_infiltration(1)*0.5*1000.0, river_volume, current_water_volume(1)
        stop
    end if
    write (*, '(*(g0,1x))') 'RESULT', initial_water, soil_water_storage(1,1), interception_storage(1,1), &
        & interception_et_output(1), soil_vegetation_et_output(1), precipitation(1), &
        & groundwater_runoff_depth_output(1), floodplain_infiltration(1)
end program model_settings_driver
