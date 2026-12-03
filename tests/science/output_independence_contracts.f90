program output_independence_contracts
    use, intrinsic :: iso_fortran_env, only: real64
    use config, only: &
        & allocate_config, &
        & catchment_count, &
        & courant_alpha, &
        & downstream_water_surface_slope, &
        & face_count, &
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
        & overland_flow_width, &
        & overland_manning_n, &
        & pseudo_2d_enabled, &
        & routing_method, &
        & substitution_enabled, &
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
        & air_pressure, &
        & air_temperature, &
        & allocate_forcing, &
        & precipitation, &
        & previous_air_temperature, &
        & relative_humidity, &
        & solar_input, &
        & wind_speed
    use parameters, only: &
        & albedo, &
        & allocate_parameters, &
        & area_table, &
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
        & capillary_flux, &
        & catchment_q_current, &
        & current_flooded_area, &
        & current_water_volume, &
        & day, &
        & day_of_year, &
        & et_output, &
        & et_resistance_factor, &
        & floodplain_infiltration, &
        & groundwater_storage, &
        & inertial_q, &
        & interception_et_output, &
        & interception_storage, &
        & month, &
        & neighbor_q, &
        & open_water_et_output, &
        & previous_outer_discharge, &
        & previous_water_volume, &
        & soil_vegetation_et_output, &
        & soil_water_output, &
        & soil_water_storage, &
        & stage_table_index, &
        & subsurface_storage, &
        & surface_storage, &
        & throughfall, &
        & total_water_storage, &
        & water_depth, &
        & water_surface_elevation, &
        & year
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use catchment_balance, only: initialize_catchment
    use runner, only: run_hydrology_step
    use output_io, only: pack_model_outputs
    use reservoirs, only: initialize_reservoir_state
    implicit none
    integer :: run
    integer :: i_step
    real(real64) :: expected(24, 3)
    real(real64) :: trajectory(24)

    catchment_count = 1
    hru_count = 2
    model_timestep = 60
    first_subbasin = 1
    last_subbasin = 1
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
    face_count = 0
    pseudo_2d_enabled = 0
    downstream_water_surface_slope = 0.001
    overland_flow_width = 1
    overland_manning_n = 0.03
    year = 2001
    month = 1
    day = 1
    do run = 1, 2
        catchment_subbasin = 1
        catchment_area = 10
        catchment_lat = -10
        climate_region = 1
        hru_percentage(1, :) = [35., 65.]
        max_soil_water_storage = 200
        b_arno = 0.2
        subsurface_conductivity = 4
        groundwater_conductivity = 1
        lambda_brooks_corey = 0.5
        max_capillary_flux = 0
        capillary_threshold_fraction = 0.1
        floodplain_infiltration_rate = 0
        albedo = 0.2
        leaf_area_index = 2
        vegetation_height = 2
        surface_resistance = 100
        specific_baseflow = 0.01
        groundwater_routing_coefficient = 24
        subsurface_routing_coefficient = 1
        surface_routing_coefficient = 1
        time_of_concentration = 86400
        call initialize_catchment
        soil_water_storage(1, :) = [100._real64, 150._real64]
        interception_storage(1, :) = [0.001_real64, 0.003_real64]
        month = 1
        day_of_year = 100
        use_radiation_timeseries = 1
        monthly_radiation_option = 2
        precipitation = 0.1
        air_temperature = 25
        previous_air_temperature = 24
        air_pressure = 100
        relative_humidity = 70
        wind_speed = 2
        solar_input = 15
        river_width = 10
        river_length = 1
        n_manning = 0.03
        bankfull_depth = 1
        floodplain_point_count = 1
        thread_count = 1
        courant_alpha = 0.01
        downstream_water_surface_slope = 0.001
        routing_method = 1
        inertial_catchment_count = 1
        routing_downstream_catchment = -1
        upstream_topology = 0
        stage_table(1:3, 1) = [0._real64, 1._real64, 2._real64]
        volume_table(1:3, 1) = [0._real64, 10000._real64, 20000._real64]
        area_table(1:3, 1) = 0.01_real64
        water_depth = 1
        inertial_q = 0.1
        previous_outer_discharge = 0.1
        neighbor_q = 0
        current_water_volume = 10000
        previous_water_volume = 10000
        current_flooded_area = 0.01_real64
        stage_table_index = 1
        substitution_enabled = 0
        call initialize_reservoir_state
        do i_step = 1, 3
            call run_hydrology_step( &
                & i_step)
            if (run == 2) then
                call pack_model_outputs
                call pack_model_outputs
            end if
            trajectory = [ &
                & real(soil_water_storage(1, 1), real64), &
                & real(soil_water_storage(1, 2), real64), &
                & real(capillary_flux(1, 1), real64), &
                & real(capillary_flux(1, 2), real64), &
                & real(interception_storage(1, 1), real64), &
                & real(interception_storage(1, 2), real64), &
                & real(groundwater_storage(1), real64), &
                & real(subsurface_storage(1), real64), &
                & real(surface_storage(1), real64), &
                & real(inertial_q(1), real64), &
                & real(current_water_volume(1), real64), &
                & real(water_depth(1), real64), &
                & real(water_surface_elevation(1), real64), &
                & real(previous_outer_discharge(1), real64), &
                & real(catchment_q_current(1), real64), &
                & real(throughfall(1), real64), &
                & real(floodplain_infiltration(1), real64), &
                & real(et_output(1), real64), &
                & real(interception_et_output(1), real64), &
                & real(soil_vegetation_et_output(1), real64), &
                & real(open_water_et_output(1), real64), &
                & real(soil_water_output(1), real64), &
                & real(total_water_storage(1), real64), &
                & real(et_resistance_factor, real64)]
            if (.not. all(ieee_is_finite(trajectory))) error stop 'Nonfinite trajectory'
            if (min(et_output(1), interception_et_output(1), soil_vegetation_et_output(1), open_water_et_output(1)) <= 0) then
                error stop 'Missing ET accumulation'
            end if
            if (run == 1) then
                expected(:, i_step) = trajectory
            else if (any(expected(:, i_step) /= trajectory)) then
                error stop 'Repeated output packing changed the trajectory'
            end if
        end do
    end do
end program output_independence_contracts
