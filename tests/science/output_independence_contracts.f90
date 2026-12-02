program output_independence_contracts
    use, intrinsic :: iso_fortran_env, only: real64
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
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
        & boundary_discharge, &
        & series_constant, &
        & routing_options, &
        & river_parameters, &
        & river_boundaries, &
        & land_river_exchange, &
        & river_state
    use diagnostics_types, only: &
        & water_diagnostics
    use initialization, only: &
        & allocate_domains
    use land_step, only: &
        & initialize_catchment
    use advance, only: &
        & advance_one_step
    use output_io, only: &
        & output_buffers, &
        & allocate_output_buffers, &
        & pack_model_outputs
    implicit none
    type :: simulation_case
        type(run_settings) :: settings
        type(simulation_clock) :: clock
        type(io_settings) :: io
        type(catchment_geometry) :: basin
        type(river_geometry) :: channels
        type(meteorological_options) :: weather_options
        type(atmospheric_forcing) :: weather
        type(soil_parameters) :: soil
        type(vegetation_parameters) :: vegetation
        type(catchment_parameters) :: catchment
        type(soil_state) :: water
        type(canopy_state) :: canopy
        type(catchment_state) :: stores
        type(routing_options) :: options
        type(river_parameters) :: coefficients
        type(river_boundaries) :: boundaries
        type(land_river_exchange) :: exchange
        type(river_state) :: hydraulics
        type(water_diagnostics) :: diagnostics
        type(evapotranspiration_memory) :: memory
    end type simulation_case
    type(simulation_case) :: recorded
    type(simulation_case) :: unrecorded
    type(output_buffers) :: records
    integer :: i_step

    call prepare_case( &
        & recorded)
    unrecorded = recorded
    call allocate_output_buffers( &
        & records, &
        & 1)
    do i_step = 1, 3
        call advance_case( &
            & recorded, &
            & i_step)
        call advance_case( &
            & unrecorded, &
            & i_step)
        recorded%io%write_discharge = 1
        recorded%io%write_water_surface_elevation = 1
        ! Repeated serialization has no state or diagnostic side effects.
        call pack_model_outputs( &
            & recorded%basin, &
            & recorded%channels, &
            & recorded%coefficients, &
            & recorded%exchange, &
            & recorded%hydraulics, &
            & recorded%diagnostics, &
            & records)
        call pack_model_outputs( &
            & recorded%basin, &
            & recorded%channels, &
            & recorded%coefficients, &
            & recorded%exchange, &
            & recorded%hydraulics, &
            & recorded%diagnostics, &
            & records)
        if (any(recorded%diagnostics%river%channel_forward_volume /= unrecorded%diagnostics%river%channel_forward_volume) &
            & .or. any(recorded%diagnostics%river%channel_reverse_volume /= unrecorded%diagnostics%river%channel_reverse_volume) &
            & .or. any(recorded%diagnostics%river%lateral_forward_volume /= unrecorded%diagnostics%river%lateral_forward_volume) &
            & .or. any(recorded%diagnostics%river%lateral_reverse_volume /= unrecorded%diagnostics%river%lateral_reverse_volume)) &
            & error stop 'Packing changed accepted directional diagnostics'
        if (.not. all(ieee_is_finite(recorded%water%soil_water_storage))) error stop 'Nonfinite trajectory'
        if (any(recorded%water%soil_water_storage /= unrecorded%water%soil_water_storage)) error stop 'Serialization changed state'
        if (.not. all(ieee_is_finite(recorded%water%capillary_flux))) error stop 'Nonfinite trajectory'
        if (any(recorded%water%capillary_flux /= unrecorded%water%capillary_flux)) error stop 'Serialization changed state'
        if (.not. all(ieee_is_finite(recorded%canopy%interception_storage))) error stop 'Nonfinite trajectory'
        if (any(recorded%canopy%interception_storage /= unrecorded%canopy%interception_storage)) then
            error stop 'Serialization changed state'
        end if
        if (.not. all(ieee_is_finite(recorded%stores%groundwater_storage))) error stop 'Nonfinite trajectory'
        if (any(recorded%stores%groundwater_storage /= unrecorded%stores%groundwater_storage)) then
            error stop 'Serialization changed state'
        end if
        if (.not. all(ieee_is_finite(recorded%stores%subsurface_storage))) error stop 'Nonfinite trajectory'
        if (any(recorded%stores%subsurface_storage /= unrecorded%stores%subsurface_storage)) then
            error stop 'Serialization changed state'
        end if
        if (.not. all(ieee_is_finite(recorded%stores%surface_storage))) error stop 'Nonfinite trajectory'
        if (any(recorded%stores%surface_storage /= unrecorded%stores%surface_storage)) error stop 'Serialization changed state'
        if (.not. all(ieee_is_finite(recorded%hydraulics%inertial_q))) error stop 'Nonfinite trajectory'
        if (any(recorded%hydraulics%inertial_q /= unrecorded%hydraulics%inertial_q)) error stop 'Serialization changed state'
        if (.not. all(ieee_is_finite(recorded%hydraulics%current_water_volume))) error stop 'Nonfinite trajectory'
        if (any(recorded%hydraulics%current_water_volume /= unrecorded%hydraulics%current_water_volume)) then
            error stop 'Serialization changed state'
        end if
        if (.not. all(ieee_is_finite(recorded%hydraulics%water_depth))) error stop 'Nonfinite trajectory'
        if (any(recorded%hydraulics%water_depth /= unrecorded%hydraulics%water_depth)) error stop 'Serialization changed state'
        if (.not. all(ieee_is_finite(recorded%hydraulics%water_surface_elevation))) error stop 'Nonfinite trajectory'
        if (any(recorded%hydraulics%water_surface_elevation /= unrecorded%hydraulics%water_surface_elevation)) then
            error stop 'Serialization changed state'
        end if
        if (.not. all(ieee_is_finite(recorded%hydraulics%previous_outer_discharge))) error stop 'Nonfinite trajectory'
        if (any(recorded%hydraulics%previous_outer_discharge /= unrecorded%hydraulics%previous_outer_discharge)) then
            error stop 'Serialization changed state'
        end if
        if (.not. all(ieee_is_finite(recorded%exchange%catchment_q_current))) error stop 'Nonfinite trajectory'
        if (any(recorded%exchange%catchment_q_current /= unrecorded%exchange%catchment_q_current)) then
            error stop 'Serialization changed state'
        end if
        if (.not. all(ieee_is_finite(recorded%exchange%throughfall))) error stop 'Nonfinite trajectory'
        if (any(recorded%exchange%throughfall /= unrecorded%exchange%throughfall)) error stop 'Serialization changed state'
        if (.not. all(ieee_is_finite(recorded%exchange%floodplain_infiltration))) error stop 'Nonfinite trajectory'
        if (any(recorded%exchange%floodplain_infiltration /= unrecorded%exchange%floodplain_infiltration)) then
            error stop 'Serialization changed state'
        end if
        if (.not. all(ieee_is_finite(recorded%diagnostics%et%total))) error stop 'Nonfinite trajectory'
        if (any(recorded%diagnostics%et%total /= unrecorded%diagnostics%et%total)) error stop 'Serialization changed state'
        if (.not. all(ieee_is_finite(recorded%diagnostics%et%interception))) error stop 'Nonfinite trajectory'
        if (any(recorded%diagnostics%et%interception /= unrecorded%diagnostics%et%interception)) then
            error stop 'Serialization changed state'
        end if
        if (.not. all(ieee_is_finite(recorded%diagnostics%et%soil_vegetation))) error stop 'Nonfinite trajectory'
        if (any(recorded%diagnostics%et%soil_vegetation /= unrecorded%diagnostics%et%soil_vegetation)) then
            error stop 'Serialization changed state'
        end if
        if (.not. all(ieee_is_finite(recorded%diagnostics%et%open_water))) error stop 'Nonfinite trajectory'
        if (any(recorded%diagnostics%et%open_water /= unrecorded%diagnostics%et%open_water)) then
            error stop 'Serialization changed state'
        end if
        if (.not. all(ieee_is_finite(recorded%diagnostics%land%soil_water))) error stop 'Nonfinite trajectory'
        if (any(recorded%diagnostics%land%soil_water /= unrecorded%diagnostics%land%soil_water)) then
            error stop 'Serialization changed state'
        end if
        if (.not. all(ieee_is_finite(recorded%diagnostics%total_water_storage))) error stop 'Nonfinite trajectory'
        if (any(recorded%diagnostics%total_water_storage /= unrecorded%diagnostics%total_water_storage)) then
            error stop 'Serialization changed state'
        end if
        if (recorded%memory%resistance_factor /= unrecorded%memory%resistance_factor) error stop 'ET memory changed'
        if (any(recorded%diagnostics%et%total <= 0)) error stop 'Total ET was not accumulated'
        if (any(recorded%diagnostics%et%interception <= 0)) error stop 'Canopy ET was not accumulated'
        if (any(recorded%diagnostics%et%soil_vegetation <= 0)) error stop 'Soil ET was not accumulated'
        if (any(recorded%diagnostics%et%open_water <= 0)) error stop 'Floodplain ET was not accumulated'
    end do
contains
    subroutine prepare_case( &
        & model)
        type(simulation_case), intent(inout) :: model
        ! A prescribed outgoing transfer still advances the full land and ET trajectory.
        model%boundaries%prescribed%enabled = .true.
        allocate (model%boundaries%prescribed%definitions(1))
        allocate (model%boundaries%prescribed%series(0))
        model%boundaries%prescribed%definitions(1)%id = 'controlled'
        model%boundaries%prescribed%definitions(1)%catchment = 1
        model%boundaries%prescribed%definitions(1)%condition = boundary_discharge
        model%boundaries%prescribed%definitions(1)%mode = series_constant
        model%boundaries%prescribed%definitions(1)%constant_value = 0.1_real64
        model%settings%model_timestep = 60
        model%settings%timestep_count = 3
        model%settings%first_subbasin = 1
        model%settings%last_subbasin = 1
        model%basin%catchment_count = 1
        model%basin%hru_count = 2
        model%basin%subbasin_count = 1
        model%basin%climate_region_count = 1
        call allocate_domains( &
            & model%settings, &
            & model%io, &
            & model%basin, &
            & model%channels, &
            & model%weather, &
            & model%soil, &
            & model%vegetation, &
            & model%catchment, &
            & model%water, &
            & model%canopy, &
            & model%stores, &
            & model%coefficients, &
            & model%boundaries, &
            & model%exchange, &
            & model%hydraulics, &
            & model%diagnostics, &
            & model%options)
        model%basin%catchment_subbasin = 1
        model%basin%catchment_area = 10
        model%basin%catchment_lat = -10
        model%basin%climate_region = 1
        model%basin%hru_percentage(1, :) = [35., 65.]
        model%soil%max_soil_water_storage = 200
        model%soil%b_arno = 0.2
        model%soil%subsurface_conductivity = 4
        model%soil%groundwater_conductivity = 1
        model%soil%lambda_brooks_corey = 0.5
        model%soil%max_capillary_flux = 0
        model%soil%capillary_threshold_fraction = 0.1
        model%soil%floodplain_infiltration_rate = 0
        model%vegetation%albedo = 0.2
        model%vegetation%leaf_area_index = 2
        model%vegetation%vegetation_height = 2
        model%vegetation%surface_resistance = 100
        model%catchment%specific_baseflow = 0.01
        model%catchment%groundwater_routing_coefficient = 24
        model%catchment%subsurface_routing_coefficient = 1
        model%catchment%surface_routing_coefficient = 1
        model%catchment%time_of_concentration = 86400
        call initialize_catchment( &
            & model%basin, &
            & model%weather, &
            & model%soil, &
            & model%catchment, &
            & model%water, &
            & model%canopy, &
            & model%stores, &
            & model%exchange, &
            & model%settings%initial_soil_water_fraction)
        model%water%soil_water_storage(1, :) = [100._real64, 150._real64]
        model%canopy%interception_storage(1, :) = [0.001_real64, 0.003_real64]
        model%clock%month = 1
        model%clock%day_of_year = 100
        model%weather_options%use_radiation_timeseries = 1
        model%weather_options%monthly_radiation_option = 2
        model%weather%precipitation = 0.1
        model%weather%air_temperature = 25
        model%weather%previous_air_temperature = 24
        model%weather%air_pressure = 100
        model%weather%relative_humidity = 70
        model%weather%wind_speed = 2
        model%weather%solar_input = 15
        model%channels%river_width = 10
        model%channels%river_length = 1
        model%channels%n_manning = 0.03
        model%channels%bankfull_depth = 1
        model%channels%floodplain_point_count = 1
        model%options%thread_count = 1
        model%options%courant_alpha = 0.01
        model%options%downstream_water_surface_slope = 0.001
        model%coefficients%routing_method = 1
        model%coefficients%inertial_catchment_count = 1
        model%coefficients%routing_downstream_catchment = -1
        model%coefficients%upstream_topology = 0
        model%coefficients%stage_table(1:3, 1) = [0._real64, 1._real64, 2._real64]
        model%coefficients%volume_table(1:3, 1) = [0._real64, 10000._real64, 20000._real64]
        model%coefficients%area_table(1:3, 1) = 0.01_real64
        model%hydraulics%water_depth = 1
        model%hydraulics%inertial_q = 0.1
        model%hydraulics%previous_outer_discharge = 0.1
        model%hydraulics%neighbor_q = 0
        model%hydraulics%current_water_volume = 10000
        model%hydraulics%previous_water_volume = 10000
        model%hydraulics%current_flooded_area = 0.01_real64
        model%hydraulics%stage_table_index = 1


    end subroutine prepare_case

    subroutine advance_case( &
        & model, &
        & i_step)
        type(simulation_case), intent(inout) :: model
        integer, intent(in) :: i_step
        call advance_one_step( &
            & model%settings, &
            & model%clock, &
            & model%basin, &
            & model%channels, &
            & model%weather_options, &
            & model%weather, &
            & model%soil, &
            & model%vegetation, &
            & model%catchment, &
            & model%water, &
            & model%canopy, &
            & model%stores, &
            & model%options, &
            & model%coefficients, &
            & model%boundaries, &
            & model%exchange, &
            & model%hydraulics, &
            & model%diagnostics, &
            & model%memory, &
            & i_step)
    end subroutine advance_case
end program output_independence_contracts
