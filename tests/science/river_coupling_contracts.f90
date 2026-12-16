program river_coupling_contracts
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
        & monthly_radiation_option, &
        & muskingum_substep_count, &
        & routing_method, &
        & thread_count, &
        & use_radiation_timeseries
    use attributes, only: &
        & allocate_attributes, &
        & bankfull_depth, &
        & catchment_area, &
        & catchment_lat, &
        & catchment_subbasin, &
        & climate_region, &
        & floodplain_point_count, &
        & hru_percentage, &
        & n_manning, &
        & river_length, &
        & river_width
    use forcing, only: &
        & allocate_forcing, &
        & air_pressure, &
        & air_temperature, &
        & precipitation, &
        & previous_air_temperature, &
        & relative_humidity, &
        & solar_input, &
        & wind_speed
    use parameters, only: &
        & allocate_parameters, &
        & area_table, &
        & albedo, &
        & b_arno, &
        & capillary_threshold_fraction, &
        & floodplain_infiltration_rate, &
        & groundwater_conductivity, &
        & groundwater_routing_coefficient, &
        & lambda_brooks_corey, &
        & leaf_area_index, &
        & max_capillary_flux, &
        & max_soil_water_storage, &
        & routing_downstream_catchment, &
        & specific_baseflow, &
        & stage_table, &
        & subsurface_conductivity, &
        & subsurface_routing_coefficient, &
        & surface_resistance, &
        & surface_routing_coefficient, &
        & time_of_concentration, &
        & upstream_topology, &
        & vegetation_height, &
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
    use catchment, only: initialize_catchment
    use runner, only: run_hydrology_step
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
    ! The retired reservoir path bypassed land calculations. This land state
    ! instead releases 36000 m3 / 3600 s = 10 m3/s during the current step.
    catchment_lat = -10
    climate_region = 1
    hru_percentage = 100
    max_soil_water_storage = 200
    b_arno = 0.2
    subsurface_conductivity = 0
    groundwater_conductivity = 0
    lambda_brooks_corey = 0.5
    max_capillary_flux = 0
    capillary_threshold_fraction = 0.1
    floodplain_infiltration_rate = 0
    albedo = 0.2
    leaf_area_index = 0
    vegetation_height = 2
    surface_resistance = 100
    specific_baseflow = 1
    groundwater_routing_coefficient = 1
    subsurface_routing_coefficient = 1
    surface_routing_coefficient = 1
    time_of_concentration = 86400
    call initialize_catchment
    use_radiation_timeseries = 1
    monthly_radiation_option = 2
    air_temperature = 25
    previous_air_temperature = 24
    air_pressure = 100
    relative_humidity = 70
    wind_speed = 2
    solar_input = 0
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
    groundwater_q = 0
    subsurface_q = 0
    surface_q = 0
    throughfall = 0
    potential_open_water_et = 0
    floodplain_infiltration = 0
    total_water_storage = 0
    et_output = 0
    open_water_et_output = 0
    precipitation = 0
    call run_hydrology_step( &
        & 1)
    if (previous_outer_discharge(1) /= real(inertial_q(1), kind(previous_outer_discharge(1)))) &
        & error stop 'Outer-step discharge history'
    if (catchment_q_current(1) /= 10._real64) error stop 'Current lateral flow was delayed'

end program river_coupling_contracts
