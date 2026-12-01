! Synthetic one-catchment runs through the public production interfaces.
program model_settings_driver
    use, intrinsic :: iso_fortran_env, only: real64
    use configuration_types, only: run_settings, simulation_clock, io_settings
    use geometry_types, only: catchment_geometry, river_geometry
    use meteorology_types, only: meteorological_options, atmospheric_forcing
    use land_types, only: soil_parameters, vegetation_parameters, catchment_parameters, &
        & soil_state, canopy_state, catchment_state, evapotranspiration_memory
    use river_types, only: routing_options, river_parameters, river_boundaries, land_river_exchange, river_state
    use reservoir_types, only: reservoir_data
    use diagnostics_types, only: water_diagnostics
    use file_units, only: io_unit_log
    use configuration_io, only: read_model_configuration
    use initialization, only: allocate_domains
    use static_input_io, only: read_catchment_inputs
    use land_step, only: initialize_catchment, advance_land
    use river_muskingum_cunge, only: calculate_muskingum_cunge_parameters, &
        & initialize_muskingum_cunge_routing, route_muskingum_cunge_network
    use hotstart_io, only: read_hotstart
    implicit none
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
    type(evapotranspiration_memory) :: memory
    type(routing_options) :: options
    type(river_parameters) :: coefficients
    type(river_boundaries) :: boundaries
    type(land_river_exchange) :: exchange
    type(river_state) :: hydraulics
    type(reservoir_data) :: reservoirs
    type(water_diagnostics) :: diagnostics
    character(30) :: mode
    real(real64) :: initial_water
    call get_command_argument(1, mode)
    io%input_directory = './input/'
    io%hotstart_input_directory = './hotstart/'
    call read_model_configuration(settings, clock, io, basin, weather_options, options, reservoirs)
    if (mode == 'config') stop
    call allocate_domains(settings, io, basin, channels, weather, soil, vegetation, catchment, &
        & water, canopy, stores, coefficients, boundaries, exchange, hydraulics, reservoirs, diagnostics, options)
    open (io_unit_log, file='model.log')
    call read_catchment_inputs(settings, io, basin, channels, soil, vegetation, catchment, options, coefficients)
    if (mode == 'static') then
        write (*, '(*(g0,1x))') 'RESULT', coefficients%reference_q(1), vegetation%surface_resistance(1,1,1)
        stop
    end if
    boundaries%substitution_enabled = 0
    catchment%time_of_concentration = 1000000.0
    call initialize_catchment(basin, weather, soil, catchment, water, canopy, stores, exchange, settings%initial_soil_water_fraction)
    initial_water = water%soil_water_storage(1,1)
    coefficients%muskingum_reach_count = 0
    if (mode == 'routing') call calculate_muskingum_cunge_parameters(settings, basin, channels, coefficients, options)
    call initialize_muskingum_cunge_routing(basin, coefficients, boundaries, exchange, hydraulics)
    hydraulics%groundwater_routing_volume = 0.0
    hydraulics%subsurface_routing_volume = 0.0
    hydraulics%surface_routing_volume = 0.0
    if (mode == 'restart') then
        call read_hotstart(clock, io, basin, weather, water, canopy, stores, coefficients, exchange, hydraulics)
        write (*, '(*(g0,1x))') 'RESULT', initial_water, water%soil_water_storage(1,1)
        stop
    end if
    if (mode == 'routing') then
        exchange%groundwater_q = exchange%groundwater_q + 1.0
        call route_muskingum_cunge_network(settings, basin, channels, coefficients, boundaries, &
            & exchange, hydraulics, diagnostics%river, 1, options)
        write (*, '(a,6(es25.16,1x))') 'RESULT', real(coefficients%muskingum_timestep(1),real64), &
            & real(coefficients%muskingum_reach_count(1),real64), real(size(hydraulics%incoming_q_boundary,2),real64), hydraulics%incoming_q_boundary(1,1), &
            & hydraulics%incoming_q_boundary(1,options%muskingum_substep_count+1), hydraulics%outgoing_q_current(1)
        stop
    end if
    weather%air_temperature = 25.0
    weather%previous_air_temperature = 25.0
    weather%air_pressure = 101.3
    weather%relative_humidity = 50.0
    weather%wind_speed = 2.0
    weather%solar_input = 20.0
    weather%precipitation = 10.0
    hydraulics%current_flooded_area = 0.5
    if (mode == 'dry') weather%precipitation = 0.0
    if (mode == 'flood') coefficients%routing_method = 1
    call advance_land(settings, clock, basin, weather_options, weather, soil, vegetation, catchment, water, &
        & canopy, stores, coefficients%routing_method, boundaries%substitution_enabled, exchange, &
        & hydraulics%current_flooded_area, diagnostics, memory)
    write (*, '(*(g0,1x))') 'RESULT', initial_water, water%soil_water_storage(1,1), canopy%interception_storage(1,1), &
        & diagnostics%et%interception(1), diagnostics%et%soil_vegetation(1), weather%precipitation(1), &
        & diagnostics%land%groundwater_runoff_depth(1), exchange%floodplain_infiltration(1), diagnostics%land%subsurface_runoff_depth(1)
end program model_settings_driver
