program river_coupling_contracts
    use forcing, only: allocate_boundary_forcing
    use config, only: &
        & boundaries_enabled, &
        & boundary_discharge, &
        & catchment_count, &
        & courant_alpha, &
        & downstream_water_surface_slope, &
        & first_subbasin, &
        & hru_count, &
        & inertial_catchment_count, &
        & last_subbasin, &
        & max_hru_count, &
        & max_muskingum_reach_count, &
        & max_subbasin_count, &
        & model_timestep, &
        & muskingum_substep_count, &
        & routing_method, &
        & series_constant, &
        & substitution_enabled, &
        & thread_count
    use forcing, only: &
        & boundary_catchment, &
        & boundary_condition, &
        & boundary_constant_value, &
        & boundary_id, &
        & boundary_mode, &
        & precipitation
    use iso_fortran_env, only: real64
    use config, only: &
        & allocate_config, &
        & catchment_count, &
        & courant_alpha, &
        & downstream_water_surface_slope, &
        & first_subbasin, &
        & hru_count, &
        & inertial_catchment_count, &
        & last_subbasin, &
        & max_hru_count, &
        & max_muskingum_reach_count, &
        & max_subbasin_count, &
        & model_timestep, &
        & muskingum_substep_count, &
        & routing_method, &
        & substitution_enabled, &
        & thread_count
    use attributes, only: &
        & allocate_attributes, &
        & bankfull_depth, &
        & catchment_area, &
        & catchment_subbasin, &
        & floodplain_point_count, &
        & n_manning, &
        & river_length, &
        & river_width
    use forcing, only: &
        & allocate_forcing, &
        & precipitation
    use parameters, only: &
        & allocate_parameters, &
        & area_table, &
        & routing_downstream_catchment, &
        & stage_table, &
        & upstream_topology, &
        & volume_table
    use state, only: &
        & allocate_state, &
        & catchment_q_current, &
        & current_flooded_area, &
        & current_water_volume, &
        & day, &
        & et_output, &
        & floodplain_infiltration, &
        & groundwater_q, &
        & inertial_q, &
        & month, &
        & neighbor_q, &
        & open_water_et_output, &
        & potential_open_water_et, &
        & previous_outer_discharge, &
        & previous_water_volume, &
        & stage_table_index, &
        & subsurface_q, &
        & surface_q, &
        & throughfall, &
        & total_water_storage, &
        & water_depth, &
        & water_surface_elevation, &
        & year
    use river_inertial, only: route_inertial_flow
    use state, only: reset_river_interval_diagnostics
    implicit none

    hru_count = 1
    call allocate_config( &
        & 1, &
        & 3)
    call allocate_attributes( &
        & 1, &
        & hru_count)
    call allocate_state( &
        & 1, &
        & hru_count, &
        & max_muskingum_reach_count, &
        & muskingum_substep_count)
    call allocate_parameters( &
        & 1, &
        & 1, &
        & hru_count, &
        & 1, &
        & max_hru_count, &
        & max_subbasin_count, &
        & max_muskingum_reach_count)
    call allocate_forcing( &
        & 1, &
        & 0, &
        & 3)
    downstream_water_surface_slope = 0.001
    year = 2001
    month = 1
    day = 1
    first_subbasin = 1
    last_subbasin = 1
    model_timestep = 4
    catchment_count = 1
    catchment_subbasin = 1
    catchment_area = 10
    river_width = 10
    river_length = 1
    n_manning = 0.03
    bankfull_depth = 1
    floodplain_point_count = 1
    thread_count = 1
    courant_alpha = 0.001
    routing_method = 1
    inertial_catchment_count = 1
    routing_downstream_catchment = -1
    upstream_topology = 0
    stage_table(1:3, 1) = [0._real64, 1._real64, 2._real64]
    volume_table(1:3, 1) = [0._real64, 100._real64, 200._real64]
    area_table(1:3, 1) = 0.01_real64
    water_depth = 1
    inertial_q = 8
    previous_outer_discharge = 8
    neighbor_q = 0
    previous_water_volume = 100
    current_water_volume = 100
    current_flooded_area = 0.01_real64
    stage_table_index = 1
    groundwater_q = 10
    subsurface_q = 0
    surface_q = 0
    throughfall = 0
    potential_open_water_et = 0
    floodplain_infiltration = 0
    total_water_storage = 0
    et_output = 0
    open_water_et_output = 0
    call allocate_boundary_forcing( &
        & 1)
    boundaries_enabled = 1
    boundary_id = 'release'
    boundary_catchment = 1
    boundary_condition = boundary_discharge
    boundary_mode = series_constant
    boundary_constant_value = 4
    substitution_enabled = 1
    precipitation = 0
    call reset_river_interval_diagnostics( &
        & catchment_count, &
        & 1)
    catchment_q_current = groundwater_q + subsurface_q + surface_q
    call route_inertial_flow( &
        & 1)
    if (inertial_q(1) /= 4._real64) error stop 'Current-step release target arrived late'
    if (current_water_volume(1) /= 100._real64) error stop 'Prescribed volume cap'
    if (water_surface_elevation(1) /= 1._real64) error stop 'Stage interpolation preceded volume cap'
    if (catchment_q_current(1) /= 10._real64) error stop 'Current lateral flow was delayed'

end program river_coupling_contracts
