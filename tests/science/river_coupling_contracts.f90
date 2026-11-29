program river_coupling_contracts
    use, intrinsic :: iso_fortran_env, only: real64
    use configuration_types, only: &
        & run_settings
    use geometry_types, only: &
        & catchment_geometry, &
        & river_geometry, &
        & allocate_catchment_geometry, &
        & allocate_river_geometry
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
        & output_buffers, &
        & allocate_water_diagnostics, &
        & allocate_output_buffers
    use reservoir_operation, only: &
        & initialize_reservoir_mapping, &
        & prepare_reservoir_coupling
    use river_step, only: &
        & advance_river_system
    implicit none
    type(run_settings) :: settings
    type(catchment_geometry) :: basin
    type(river_geometry) :: channels
    type(routing_options) :: options
    type(river_parameters) :: coefficients
    type(river_boundaries) :: boundaries
    type(land_river_exchange) :: exchange
    type(river_state) :: hydraulics
    type(reservoir_data) :: reservoir_inputs
    type(water_diagnostics) :: diagnostics
    type(output_buffers) :: outputs

    call allocate_catchment_geometry( &
        & basin, &
        & 1, &
        & 1, &
        & 1)
    call allocate_river_geometry( &
        & channels, &
        & 1)
    call allocate_river_parameters( &
        & coefficients, &
        & 1)
    call allocate_river_boundaries( &
        & boundaries, &
        & 1, &
        & 0, &
        & 1)
    call allocate_land_river_exchange( &
        & exchange, &
        & 1)
    call allocate_river_state( &
        & hydraulics, &
        & 1)
    call allocate_reservoir_data( &
        & reservoir_inputs, &
        & 1)
    call allocate_water_diagnostics( &
        & diagnostics, &
        & 1, &
        & 1)
    call allocate_output_buffers( &
        & outputs, &
        & 1)
    call initialize_reservoir_mapping( &
        & reservoir_inputs)
    settings%first_subbasin = 1
    settings%last_subbasin = 1
    settings%model_timestep = 4
    basin%catchment_count = 1
    basin%catchment_subbasin = 1
    basin%catchment_area = 10
    channels%river_width = 10
    channels%river_length = 1
    channels%n_manning = 0.03
    channels%bankfull_depth = 1
    channels%floodplain_point_count = 1
    options%thread_count = 1
    options%courant_alpha = 0.001
    coefficients%routing_method = 1
    coefficients%inertial_catchment_count = 1
    coefficients%routing_downstream_catchment = -1
    coefficients%upstream_topology = 0
    coefficients%stage_table(1:3, 1) = [0._real64, 1._real64, 2._real64]
    coefficients%volume_table(1:3, 1) = [0._real64, 100._real64, 200._real64]
    coefficients%area_table(1:3, 1) = 0.01_real64
    hydraulics%water_depth = 1
    hydraulics%inertial_q = 8
    hydraulics%previous_outer_discharge = 8
    hydraulics%neighbor_q = 0
    hydraulics%previous_water_volume = 100
    hydraulics%current_water_volume = 100
    hydraulics%current_flooded_area = 0.01_real64
    hydraulics%stage_table_index = 1
    exchange%groundwater_q = 10
    exchange%subsurface_q = 0
    exchange%surface_q = 0
    exchange%throughfall = 0
    exchange%potential_open_water_et = 0
    exchange%floodplain_infiltration = 0
    diagnostics%total_water_storage = 0
    outputs%et_output = 0
    outputs%open_water_et_output = 0
    reservoir_inputs%reservoir_count = 1
    reservoir_inputs%reservoir_index_by_catchment = 1
    reservoir_inputs%reservoir_start_timestep = 1
    allocate (reservoir_inputs%reservoir_outflow(1, 1))
    reservoir_inputs%reservoir_outflow = 4
    call prepare_reservoir_coupling( &
        & reservoir_inputs, &
        & basin%catchment_subbasin, &
        & 1, &
        & 1, &
        & boundaries%reservoirs)

    ! Known outer-step history supplies a reproducible boundary across multiple CFL intervals.
    call advance_river_system( &
        & settings, &
        & basin, &
        & channels, &
        & options, &
        & coefficients, &
        & boundaries, &
        & exchange, &
        & hydraulics, &
        & reservoir_inputs, &
        & diagnostics, &
        & outputs, &
        & 1)
    if (hydraulics%inertial_q(1) /= 4._real64) error stop 'Current-step release target arrived late'
    if (hydraulics%current_water_volume(1) /= 100._real64) error stop 'Prescribed volume cap'
    if (hydraulics%water_surface_elevation(1) /= 1._real64) error stop 'Stage interpolation preceded volume cap'
    if (hydraulics%previous_outer_discharge(1) /= 8) error stop 'Substep changed outer-step history'
    if (exchange%catchment_q_current(1) /= 10._real64) error stop 'Current lateral flow was delayed'
end program river_coupling_contracts
