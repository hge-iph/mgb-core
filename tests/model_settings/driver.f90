! Synthetic one-catchment runs through the public production interfaces.
program model_settings_driver
    use, intrinsic :: iso_fortran_env, only: real64
    use config
    use attributes
    use parameters
    use state
    use forcing
    use configuration_io, only: read_model_configuration
    use runner, only: prepare_catchment_inputs
    use static_input_io, only: read_catchment_inputs
    use catchment, only: initialize_catchment, update_catchment
    use river_muskingum, only: calculate_muskingum_cunge_parameters, initialize_muskingum_cunge_routing, route_muskingum_cunge_network
    use hotstart_io, only: read_hotstart, write_hotstart
    use boundary_io, only: read_boundary_data
    use river_prescribed_boundary, only: &
        & boundary_value, &
        & boundary_integral, &
        & boundary_is_active, &
        & assimilation_is_active, &
        & discharge_correction_volume
    implicit none
    character(30) :: mode
    logical :: active
    logical :: substep_active
    real(real64) :: start_time, discharge, level, applied
    real(real64) :: initial_water
    integer, allocatable :: input_catchment_ids(:)
    integer :: boundary_step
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
    if (mode == 'raw') then
        allocate (input_catchment_ids(catchment_count))
        call read_catchment_inputs(input_catchment_ids)
        write (*, '(*(g0,1x))') 'RESULT', hru_percentage(1,1), river_length(1)
        stop
    end if
    call prepare_catchment_inputs
    if (mode == 'assimilation_settings') then
        routing_downstream_catchment = downstream_catchment
        call read_boundary_data
        write (*, '(*(g0,1x))') 'RESULT', boundary_timescale(1), assimilation_timescale_fraction, &
            & assimilation_min_consecutive_observations, boundary_proportional_gain(1)
        stop
    end if
    if (mode == 'gate_trace' .or. mode == 'gate_pi') then
        routing_method = routing_mode
        routing_downstream_catchment = downstream_catchment
        call read_boundary_data
        call reset_river_interval_diagnostics(catchment_count, size(boundary_id))
        assimilation_flow = 7
        assimilation_previous_error = 3
        do boundary_step = 0, 7
            start_time = real(boundary_step, real64)*model_timestep
            if (mode == 'gate_trace') then
                active = assimilation_is_active(1, start_time)
                substep_active = assimilation_is_active(1, start_time + 0.5_real64*model_timestep)
                write (*, '(*(g0,1x))') 'RESULT', merge(1,0,boundary_is_active(1,start_time)), &
                    & merge(1,0,active), merge(1,0,substep_active), assimilation_observation_count(1)
            else
                applied = discharge_correction_volume(1, start_time, real(model_timestep,real64), &
                    & 5.0_real64, 100.0_real64*model_timestep)/model_timestep
                write (*, '(*(g0,1x))') 'RESULT', applied, assimilation_flow(1), &
                    & assimilation_previous_error(1), assimilation_observation_count(1)
            end if
        end do
        stop
    end if
    if (mode == 'boundary_gain') then
        routing_downstream_catchment = downstream_catchment
        call read_boundary_data
        write (*, '(*(g0,1x))') 'RESULT', boundary_proportional_gain(1)
        stop
    end if
    if (mode == 'boundary') then
        routing_downstream_catchment = downstream_catchment
        call read_boundary_data
        call reset_river_interval_diagnostics( &
            & catchment_count, &
            & size(boundary_id))
        do boundary_step = 0, 2
            start_time = real(boundary_step, real64)*model_timestep
            active = boundary_is_active(1, start_time)
            level = 0
            discharge = 0
            applied = 0
            if (boundary_condition(1) == boundary_discharge) then
                discharge = boundary_integral(1, start_time, start_time + model_timestep)/model_timestep
                applied = discharge_correction_volume(1, start_time, real(model_timestep, real64), &
                    & 0.0_real64, 100.0_real64*model_timestep)/model_timestep
            else
                level = boundary_value(1, start_time)
            end if
            write (*, '(*(g0,1x))') 'RESULT', merge(1, 0, active .and. boundary_condition(1) == boundary_discharge), &
                & discharge, merge(1, 0, active .and. boundary_condition(1) == boundary_stage), level, &
                & applied, requested_volume(1), accepted_volume(1), unmet_volume(1)

        end do
        stop
    end if
    if (mode == 'gap_shortage') then
        call read_boundary_data
        call reset_river_interval_diagnostics(catchment_count, size(boundary_id))
        initial_water = discharge_correction_volume(1, 0.0_real64, 3600.0_real64, 0.0_real64, 36000.0_real64)
        applied = discharge_correction_volume(1, 3600.0_real64, 3600.0_real64, 0.0_real64, 0.0_real64)
        level = assimilation_flow(1)
        discharge = discharge_correction_volume(1, 7200.0_real64, 3600.0_real64, 0.0_real64, 36000.0_real64)
        write (*, '(*(g0,1x))') 'RESULT', initial_water, applied, level, discharge, assimilation_flow(1)
        stop
    end if
    if (mode == 'mc_reach' .or. mode == 'mc_headwater' .or. index(mode, 'mc_gap_') == 1) then
        call read_boundary_data
        ! With X=0.5 and K=dt the one-reach recurrence propagates its left input.
        muskingum_reach_count = 0
        if (index(mode, 'reach') > 0) muskingum_reach_count = 1
        muskingum_timestep = model_timestep/muskingum_substep_count
        wave_celerity = 1
        reference_q = 0
        groundwater_q = 2
        subsurface_q = 0
        surface_q = 0
        open_water_evaporation_q = 0
        groundwater_routing_volume = 0
        subsurface_routing_volume = 0
        surface_routing_volume = 0
        call initialize_muskingum_cunge_routing
        call reset_river_interval_diagnostics(catchment_count, size(boundary_id))
        call route_muskingum_cunge_network(1)
        if (index(mode, 'mc_gap_') == 1) then
            applied = assimilation_flow(1)
            call reset_river_interval_diagnostics(catchment_count, size(boundary_id))
            call route_muskingum_cunge_network(2)
            write (*, '(*(g0,1x))') 'RESULT', outgoing_q_current(1), accepted_volume(1), unmet_volume(1), &
                & applied, assimilation_flow(1)
            stop
        end if
        write (*, '(*(g0,1x))') 'RESULT', outgoing_q_current(1), accepted_volume(1), unmet_volume(1), &
            & groundwater_routing_volume(1), incremental_q_output(1)
        stop
    end if
    if (mode == 'prepared') then
        write (*, '(*(g0,1x))') 'RESULT', hru_percentage(1,:), river_length(1)
        stop
    end if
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
    if (mode == 'gate_restart' .or. mode == 'window_state') then
        routing_downstream_catchment = downstream_catchment
        call read_boundary_data
        call read_hotstart
        if (mode == 'window_state') then
            write (*, '(*(g0,1x))') 'RESULT', assimilation_flow(1), assimilation_previous_error(1), &
                & assimilation_observation_count(1), assimilation_sample_time(1)
            stop
        end if
        active = assimilation_is_active(1, 0.0_real64)
        active = assimilation_is_active(1, real(model_timestep,real64))
        assimilation_flow = 7
        assimilation_previous_error = 3
        hour = 2
        hotstart_write_mode = 2
        call write_hotstart
        assimilation_observation_count = 0
        assimilation_sample_time = -1
        assimilation_flow = -1
        assimilation_previous_error = -1
        call read_hotstart
        initial_water = assimilation_observation_count(1)
        simulation_origin_time = simulation_origin_time + 2*model_timestep
        boundary_series_count = 1
        boundary_series_time = 0
        boundary_series_value = 10
        active = assimilation_is_active(1, 0.0_real64)
        substep_active = assimilation_is_active(1, 0.5_real64*model_timestep)
        write (*, '(*(g0,1x))') 'RESULT', initial_water, merge(1,0,active), merge(1,0,substep_active), &
            & assimilation_observation_count(1), assimilation_sample_time(1) - simulation_origin_time, &
            & assimilation_flow(1), assimilation_previous_error(1)
        stop
    end if
    if (mode == 'controller_restart') then
        call read_boundary_data
        call reset_river_interval_diagnostics(catchment_count, size(boundary_id))
        call read_hotstart
        initial_water = assimilation_flow(1)
        applied = discharge_correction_volume(1, 0.0_real64, 1800.0_real64, 5.0_real64, 18000.0_real64)/1800.0_real64
        hotstart_write_mode = 2
        call write_hotstart
        discharge = discharge_correction_volume(1, 1800.0_real64, 1800.0_real64, 4.0_real64, 18000.0_real64)/1800.0_real64
        assimilation_flow = -20
        assimilation_previous_error = -20
        call read_hotstart
        level = assimilation_flow(1)
        applied = discharge_correction_volume(1, 1800.0_real64, 1800.0_real64, 4.0_real64, 18000.0_real64)/1800.0_real64
        write (*, '(*(g0,1x))') 'RESULT', initial_water, level, applied, discharge
        stop
    end if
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
    if (mode == 'flood') routing_method = 1
    call update_catchment
    write (*, '(*(g0,1x))') 'RESULT', initial_water, soil_water_storage(1,1), interception_storage(1,1), &
        & interception_et_output(1), soil_vegetation_et_output(1), precipitation(1), &
        & groundwater_runoff_depth_output(1), floodplain_infiltration(1), subsurface_runoff_depth_output(1)
end program model_settings_driver
