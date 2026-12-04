program river_coupling_contracts
    use forcing, only: &
        & allocate_boundary_forcing, &
        & boundary_index_by_catchment, &
        & boundary_timescale
    use forcing, only: &
        & boundary_series_index, &
        & boundary_series_offset, &
        & boundary_series_count
    use config, only: &
        & series_instantaneous, &
        & assimilation_min_consecutive_observations
    use state, only: assimilation_flow
    use state, only: &
        & accepted_volume, &
        & channel_forward_volume, &
        & channel_reverse_volume, &
        & withdrawn_volume, &
        & added_volume
    use config, only: &
        & boundaries_enabled, &
        & boundary_discharge, &
        & boundary_stage, &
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
    use river_lateral_connections, only: compute_connection_discharge
    use parameters, only: &
        & connection_count, &
        & connection_from_catchment, &
        & connection_to_catchment, &
        & connection_mode, &
        & connection_overbank, &
        & connection_width, &
        & connection_distance, &
        & connection_manning_n, &
        & connection_sill_elevation
    use river_inertial, only: route_inertial_flow
    use state, only: reset_river_interval_diagnostics
    implicit none

    real(real64) :: face_q(1)
    real(real64) :: face_stage(2)
    real(real64) :: face_depth(2)
    real(real64) :: expected
    integer :: trial

    hru_count = 1
    assimilation_min_consecutive_observations = 1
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
    boundary_index_by_catchment = 1
    boundary_timescale = model_timestep
    boundary_constant_value = 4
    substitution_enabled = 1
    precipitation = 0
    call reset_river_interval_diagnostics( &
        & catchment_count, &
        & 1)
    catchment_q_current = groundwater_q + subsurface_q + surface_q
    call route_inertial_flow( &
        & 1)
    if (inertial_q(1) == 4._real64) error stop 'Assimilation overwrote momentum'
    if (withdrawn_volume(1) <= 0 .or. added_volume(1) /= 0) error stop 'Expected a lateral withdrawal'
    if (abs(current_water_volume(1) - (100 + 40 - channel_forward_volume(1) + channel_reverse_volume(1) &
        & + accepted_volume(1))) > 1.e-10_real64) error stop 'Local water balance'
    if (catchment_q_current(1) /= 10._real64) error stop 'Current lateral flow was delayed'

    ! A saturated withdrawal at a dry cell cannot create water or leave controller debt.
    previous_water_volume = 0
    water_depth = 0
    inertial_q = 0
    catchment_q_current = 0
    boundary_constant_value = -10
    call reset_river_interval_diagnostics( &
        & catchment_count, &
        & 1)
    call route_inertial_flow( &
        & 1)
    if (current_water_volume(1) /= 0 .or. accepted_volume(1) /= 0) error stop 'Dry-cell withdrawal'
    ! A level reach at rest has zero channel flux in the first (single) substep.
    downstream_water_surface_slope = 0
    courant_alpha = 0.9
    catchment_q_current = 0
    boundary_condition = boundary_stage
    do trial = 1, 3
        water_depth = 1
        previous_water_volume = 100
        stage_table_index = 1
        inertial_q = 0
        select case (trial)
        case (1)
            boundary_constant_value = 1.6_real64
            boundary_timescale = 8
            expected = 120
        case (2)
            boundary_constant_value = -3
            boundary_timescale = 1
            expected = 20
        case (3)
            boundary_constant_value = 2.1_real64
            boundary_timescale = 4
            expected = 650
        end select
        call reset_river_interval_diagnostics( &
            & catchment_count, &
            & 1)
        call route_inertial_flow( &
            & 1)
        if (inertial_q(1) /= 0) error stop 'Observed level changed the momentum boundary'
        if (abs(current_water_volume(1) - expected) > 1.e-10_real64) error stop 'Storage relaxation'
        if (abs(added_volume(1) - withdrawn_volume(1) - (expected - 100)) > 1.e-10_real64) error stop 'Stage water budget'
    end do

    ! A missing level observation retains the last inferred lateral flow.
    expected = assimilation_flow(1)
    boundary_mode = series_instantaneous
    boundary_series_index = 1
    boundary_series_offset = 1
    boundary_series_count = 0
    call reset_river_interval_diagnostics( &
        & catchment_count, &
        & 1)
    call route_inertial_flow( &
        & 2)
    if (assimilation_flow(1) /= expected) error stop 'Stage gap reset the correction'
    if (abs(accepted_volume(1) - expected*model_timestep) > 1.e-10_real64) error stop 'Stage gap lost its lateral flow'

    connection_count = 1
    connection_from_catchment = [1]
    connection_to_catchment = [2]
    connection_mode = [connection_overbank]
    connection_width = [10.0_real64]
    connection_distance = [100.0_real64]
    connection_manning_n = [0.03_real64]
    connection_sill_elevation = [0.0_real64]
    face_q = 0
    face_depth = 1
    do trial = 1, 4
        select case (trial)
        case (1)
            face_stage = [0.5_real64, 0.0_real64]
        case (2)
            face_stage = [2.0_real64, 0.0_real64]
        case (3)
            face_stage = [0.0_real64, 3.0_real64]
        case (4)
            face_stage = [-1.0_real64, -2.0_real64]
        end select
        call compute_connection_discharge( &
            & face_depth, &
            & face_stage, &
            & face_stage, &
            & 1.0_real64, &
            & face_q)
        if ((trial == 1 .or. trial == 4) .and. face_q(1) /= 0) error stop 'Closed overbank face'
        if (trial == 2 .and. face_q(1) <= 0) error stop 'Wet overbank donor'
        if (trial == 3 .and. face_q(1) >= 0) error stop 'Reverse overbank flow'
    end do
end program river_coupling_contracts
