! Local routing regression only. Land exchange is prescribed; land/ET science is not advanced.
program rs_routing_driver
    use, intrinsic :: iso_fortran_env, only: real32, real64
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
        & catchment_state
    use river_types, only: &
        & river_boundary_conditions, &
        & allocate_boundary_conditions, &
        & routing_options, &
        & river_parameters, &
        & river_boundaries, &
        & river_state, &
        & land_river_exchange
    use diagnostics_types, only: &
        & water_diagnostics, &
        & river_diagnostics
    use configuration_io, only: read_model_configuration
    use initialization, only: allocate_domains
    use static_input_io, only: &
        & read_catchment_inputs, &
        & read_floodplain_inputs
    use boundary_io, only: read_boundary_data
    use wind_io, only: read_wind_data
    use connection_io, only: read_connection_table
    use hotstart_io, only: &
        & read_hotstart, &
        & write_hotstart
    use river_channel_routing, only: &
        & prepare_routing, &
        & validate_routing_boundaries, &
        & update_routing_geometry, &
        & evaluate_boundary_conditions, &
        & prepare_routing_interval
    use river_step, only: advance_river_system
    use date_time, only: convert_julian_day_to_calendar
    use series_io, only: count_tokens
    use file_units, only: io_unit_log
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
    type(routing_options) :: options
    type(river_parameters) :: coefficients
    type(river_boundaries) :: boundaries
    type(river_state) :: state
    type(land_river_exchange) :: exchange
    type(water_diagnostics) :: diagnostics
    type(river_diagnostics) :: forcing_diagnostics
    type(river_boundary_conditions) :: conditions
    real(real64), allocatable :: before(:)
    real(real64), allocatable :: net(:)
    real(real64), allocatable :: residual(:)
    real(real64), allocatable :: runoff(:, :)
    real(real64), allocatable :: wind(:)
    real(real64), allocatable :: wind_source(:)
    real(real64) :: origin
    real(real64) :: volume
    real(real64) :: q
    real(real64) :: max_error
    real(real64) :: domain_error
    real(real64) :: external_error
    integer :: first
    integer :: last
    integer :: i_step
    integer :: i
    integer :: j
    integer :: n
    integer :: unit
    integer :: output_unit
    integer :: flux_unit
    integer :: budget_unit
    integer :: forcing_unit
    integer :: status
    integer :: index
    integer :: boundary_count
    integer :: boundary_unit
    logical :: valid_bracket
    integer :: origin_shift
    integer :: routing_step
    character(32) :: argument
    character(32) :: mode
    character(4096) :: seed_record

    call get_command_argument(1, argument)
    read (argument, *) first
    call get_command_argument(2, argument)
    read (argument, *) last
    call get_command_argument(3, mode)
    origin_shift = 0
    call get_command_argument(4, argument)
    if (len_trim(argument) > 0) read (argument, *) origin_shift
    io%input_directory = './input/'
    io%output_directory = './output/'
    io%hotstart_input_directory = './hotstart/'
    open (io_unit_log, file='driver.log', status='replace')
    call read_model_configuration( &
        & settings, &
        & clock, &
        & io, &
        & basin, &
        & weather_options, &
        & options)
    if (first < 1 .or. last > settings%timestep_count .or. first > last) error stop 'Invalid routing interval range'
    origin = clock%julian_day
    call allocate_domains( &
        & settings, &
        & io, &
        & basin, &
        & channels, &
        & weather, &
        & soil, &
        & vegetation, &
        & catchment, &
        & water, &
        & canopy, &
        & stores, &
        & coefficients, &
        & boundaries, &
        & exchange, &
        & state, &
        & diagnostics, &
        & options)
    call read_catchment_inputs( &
        & settings, &
        & io, &
        & basin, &
        & channels, &
        & soil, &
        & vegetation, &
        & catchment, &
        & options, &
        & coefficients)
    coefficients%routing_method = 1
    coefficients%inertial_catchment_count = basin%catchment_count
    call read_floodplain_inputs( &
        & io, &
        & basin, &
        & channels, &
        & options)
    call prepare_routing( &
        & settings, &
        & basin, &
        & channels, &
        & coefficients, &
        & options)
    boundaries%prescribed%enabled = options%boundaries_enabled == 1
    call read_boundary_data( &
        & io, &
        & settings, &
        & clock, &
        & basin, &
        & channels, &
        & coefficients, &
        & boundaries%prescribed)
    call validate_routing_boundaries( &
        & coefficients, &
        & boundaries%prescribed)
    if (options%wind_stress_enabled == 1) call read_wind_data(io, settings, clock, basin, coefficients%wind)
    if (options%lateral_connections_enabled == 1) then
        call read_connection_table( &
            & io, &
            & settings, &
            & basin, &
            & channels, &
            & coefficients%connections, &
            & state%connections)
    end if
    n = basin%catchment_count
    allocate (before(n))
    allocate (net(n))
    allocate (residual(n))
    allocate (runoff(n, settings%timestep_count))
    allocate (wind(settings%timestep_count))
    allocate (wind_source(n))
    call allocate_boundary_conditions( &
        & conditions, &
        & n)
    boundary_count = 0
    if (boundaries%prescribed%enabled) boundary_count = size(boundaries%prescribed%definitions)
    allocate (forcing_diagnostics%requested_volume(boundary_count))
    forcing_diagnostics%requested_volume = 0
    ! Dummy land payload is deterministic and deliberately excluded from restart equivalence claims.
    weather%air_temperature = 20
    water%soil_water_storage = 0
    canopy%interception_storage = 0
    stores%groundwater_storage = 0
    stores%subsurface_storage = 0
    stores%surface_storage = 0
    state%incoming_q_current = 0
    state%outgoing_q_current = 0
    state%incoming_q_previous = 0
    state%outgoing_q_previous = 0
    state%initial_river_q = 0
    state%flow_velocity = 0
    state%neighbor_q = 0
    state%previous_outer_discharge = 0
    state%inertial_q = 0
    state%previous_water_volume = 0
    state%current_water_volume = 0
    state%current_flooded_area = 0
    state%water_surface_elevation = 0
    state%water_depth = 0
    state%stage_table_index = 1
    exchange%groundwater_q = 0
    exchange%subsurface_q = 0
    exchange%surface_q = 0
    exchange%catchment_q_current = 0
    exchange%catchment_q_previous = 0
    exchange%throughfall = 0
    exchange%potential_open_water_et = 0
    exchange%floodplain_infiltration = 0
    diagnostics%total_water_storage = 0
    diagnostics%et%total = 0
    diagnostics%et%open_water = 0
    if (trim(mode) == 'seed' .or. trim(mode) == 'origin_control') then
        if (first /= 1) error stop 'Seed must begin at first interval'
        open (newunit=unit, file='input/seed.txt', status='old')
        do i = 1, n
            read (unit, '(a)', iostat=status) seed_record
            if (status /= 0) error stop 'Missing routing seed record'
            if (count_tokens(seed_record) /= 3 .or. scan(seed_record, ',/*'//achar(34)//achar(39)) /= 0) &
                & error stop 'Routing seed requires three plain numeric columns'
            read (seed_record, *, iostat=status) index, volume, q
            if (status /= 0) error stop 'Malformed routing seed'
            if (index /= i .or. .not. ieee_is_finite(volume) .or. .not. ieee_is_finite(q)) error stop 'Invalid routing seed'
            if (volume <= 0 .or. volume > maxval(coefficients%volume_table(:, i))) error stop 'Unrepresentable routing seed'
            valid_bracket = .false.
            do j = 1, channels%floodplain_point_count(i) + 1
                if (volume < coefficients%volume_table(j, i) .or. volume > coefficients%volume_table(j + 1, i)) cycle
                if (coefficients%volume_table(j + 1, i) > coefficients%volume_table(j, i)) valid_bracket = .true.
            end do
            if (.not. valid_bracket) error stop 'Seed lacks a positive-width production volume bracket'
            state%current_water_volume(i) = volume
            state%inertial_q(i) = q
        end do
        read (unit, '(a)', iostat=status) seed_record
        if (status >= 0) error stop 'Extra routing seed record'
        close (unit)
        state%previous_water_volume = state%current_water_volume
        do i = 1, n
            j = coefficients%routing_downstream_catchment(i)
            if (j > 0) state%incoming_q_current(j) = state%incoming_q_current(j)+state%inertial_q(i)
        end do
        state%incoming_q_previous = state%incoming_q_current
        state%outgoing_q_current = state%inertial_q
        state%outgoing_q_previous = state%inertial_q
        state%previous_outer_discharge = real(state%inertial_q, real32)
        call update_routing_geometry(basin, channels, coefficients, state)
        do i = 1, n
            j = state%stage_table_index(i)
            if (coefficients%volume_table(j + 1, i) <= coefficients%volume_table(j, i)) &
                & error stop 'Seed table interval has zero width'
            if (state%water_depth(i) <= 0.001) error stop 'Seed activates depth floor'
        end do
        open (newunit=unit, file='output/seed_geometry.bin', access='stream', form='unformatted', status='replace')
        write (unit) state%current_water_volume, state%inertial_q, state%water_surface_elevation, state%water_depth, &
            & state%current_flooded_area, real(state%stage_table_index, real64)
        close (unit)
    else if (trim(mode) == 'restart') then
        call set_clock( &
            & first - 1)
        call read_hotstart( &
            & clock, &
            & io, &
            & basin, &
            & channels, &
            & weather, &
            & water, &
            & canopy, &
            & stores, &
            & coefficients, &
            & exchange, &
            & state)
    else
        error stop 'Driver mode must be seed or restart'
    end if
    open (newunit=unit, file='output/loaded_state.bin', access='stream', form='unformatted', status='replace')
    write (unit) state%inertial_q, state%water_surface_elevation, state%current_water_volume, &
        & state%water_depth, state%current_flooded_area
    if (coefficients%connections%count > 0) write (unit) state%connections%discharge
    close (unit)
    open (newunit=unit, file='output/loaded_checkpoint.bin', access='stream', form='unformatted', status='replace')
    write (unit) state%inertial_q, state%water_depth, state%water_surface_elevation, state%previous_water_volume, &
        & state%current_water_volume, state%current_flooded_area, real(state%stage_table_index, real64), &
        & spread(0._real64, 1, n), state%neighbor_q
    if (coefficients%connections%count > 0) write (unit) state%connections%discharge
    close (unit)
    open (newunit=unit, file='input/exchange.txt', status='old')
    do i_step = 1, settings%timestep_count
        read (unit, *) index, volume, wind(i_step)
        if (index /= i_step .or. .not. ieee_is_finite(volume) .or. volume < 0 &
            & .or. .not. ieee_is_finite(wind(i_step)) .or. wind(i_step) < 0) error stop 'Invalid prescribed forcing'
        runoff(:, i_step) = volume
    end do
    close (unit)
    open (newunit=output_unit, file='output/state.bin', access='stream', form='unformatted', status='replace')
    open (newunit=flux_unit, file='output/flux.bin', access='stream', form='unformatted', status='replace')
    open (newunit=budget_unit, file='output/budget.txt', status='replace')
    open (newunit=boundary_unit, file='output/boundary.bin', access='stream', form='unformatted', status='replace')
    open (newunit=forcing_unit, file='output/forcing.bin', access='stream', form='unformatted', status='replace')
    write (budget_unit, '(a)') &
        & '# interval max_abs_residual sum_residual storage max_catchment sum_abs_residual external_domain_residual'
    open (newunit=unit, file='output/topology.txt', status='replace')
    do i = 1, n
        write (unit, *) i, coefficients%routing_downstream_catchment(i)
    end do
    close (unit)
    open (newunit=unit, file='output/boundary_index.txt', status='replace')
    write (unit, '(a)') '# boundary_id catchment condition mode'
    do i = 1, boundary_count
        write (unit, '(a,3(1x,i0))') trim(boundaries%prescribed%definitions(i)%id), &
            & boundaries%prescribed%definitions(i)%catchment, boundaries%prescribed%definitions(i)%condition, &
            & boundaries%prescribed%definitions(i)%mode
    end do
    close (unit)
    open (newunit=unit, file='output/lateral_index.txt', status='replace')
    write (unit, '(a)') '# connection_id from to mode width_m distance_m manning_n sill_elevation_m'
    do i = 1, coefficients%connections%count
        write (unit, '(a,3(1x,i0),4(1x,es25.16))') trim(coefficients%connections%connection_id(i)), &
            & coefficients%connections%from_catchment(i), coefficients%connections%to_catchment(i), &
            & coefficients%connections%mode(i), coefficients%connections%width(i), coefficients%connections%distance(i), &
            & coefficients%connections%manning_n(i), coefficients%connections%sill_elevation(i)
    end do
    close (unit)
    do i_step = first, last
        routing_step = i_step
        if (origin_shift > 0 .and. i_step > origin_shift) then
            routing_step = i_step - origin_shift
            if (i_step == origin_shift + 1) then
                ! Uninterrupted control: reload forcing at a new origin without serializing any state.
                call set_clock( &
                    & origin_shift)
                settings%timestep_count = settings%timestep_count - origin_shift
                call read_boundary_data( &
                    & io, &
                    & settings, &
                    & clock, &
                    & basin, &
                    & channels, &
                    & coefficients, &
                    & boundaries%prescribed)
                if (options%wind_stress_enabled == 1) call read_wind_data(io, settings, clock, basin, coefficients%wind)
            end if
        end if
        ! This audit uses production evaluators separately from the solver; it proves physical time alignment.
        call evaluate_boundary_conditions( &
            & boundaries%prescribed, &
            & real(routing_step - 1, real64)*settings%model_timestep, &
            & real(routing_step, real64)*settings%model_timestep, &
            & conditions, &
            & forcing_diagnostics)
        call prepare_routing_interval(coefficients, real(routing_step - 1, real64)*settings%model_timestep, wind_source, &
            & spread(real(wind(i_step), real32), 1, n))
        write (forcing_unit) conditions%discharge, conditions%stage, wind_source, runoff(:, i_step)
        before = state%current_water_volume
        exchange%groundwater_q = runoff(:, i_step)
        call advance_river_system( &
            & settings, &
            & basin, &
            & channels, &
            & options, &
            & coefficients, &
            & boundaries, &
            & exchange, &
            & state, &
            & diagnostics, &
            & routing_step, &
            & spread(real(wind(i_step), real32), 1, n))
        do i = 1, boundary_count
            j = boundaries%prescribed%definitions(i)%catchment
            volume = diagnostics%river%channel_forward_volume(j)-diagnostics%river%channel_reverse_volume(j)
            if (abs(diagnostics%river%accepted_volume(i)-volume) > 128*epsilon(volume) &
                & *max(1._real64, diagnostics%river%channel_forward_volume(j)+diagnostics%river%channel_reverse_volume(j))) &
                & error stop 'Boundary and channel accepted volumes disagree'
        end do
        write (boundary_unit) diagnostics%river%requested_volume, diagnostics%river%accepted_volume, diagnostics%river%unmet_volume
        net = -diagnostics%river%channel_forward_volume + diagnostics%river%channel_reverse_volume
        do i = 1, n
            j = coefficients%routing_downstream_catchment(i)
            if (j > 0) net(j) = net(j) + diagnostics%river%channel_forward_volume(i) - diagnostics%river%channel_reverse_volume(i)
        end do
        do i = 1, coefficients%connections%count
            volume = diagnostics%river%lateral_forward_volume(i) - diagnostics%river%lateral_reverse_volume(i)
            j = coefficients%connections%from_catchment(i)
            net(j) = net(j) - volume
            j = coefficients%connections%to_catchment(i)
            net(j) = net(j) + volume
        end do
        residual = state%current_water_volume - before - net - real(settings%model_timestep, real64)*runoff(:, i_step)
        max_error = maxval(abs(residual))
        domain_error = sum(residual)
        external_error = sum(state%current_water_volume) - sum(before) &
            & - real(settings%model_timestep, real64)*sum(runoff(:, i_step)) &
            & + sum(diagnostics%river%channel_forward_volume - diagnostics%river%channel_reverse_volume, &
            & mask=coefficients%routing_downstream_catchment < 0)
        ! Fixed roundoff bound in storage/transfer scale; no fitted regional tolerance.
        if (any(abs(residual) > 8192*epsilon(volume)*max(1._real64, abs(before), abs(net)))) &
            & error stop 'RS directional transfer continuity failed'
        if (abs(external_error) > 8192*epsilon(volume)*max(1._real64, sum(abs(before)), sum(abs(net)))) &
            & error stop 'RS independent external-domain continuity failed'
        if (any(.not. ieee_is_finite(state%current_water_volume)) .or. any(state%current_water_volume < 0) &
            & .or. any(.not. ieee_is_finite(state%inertial_q))) error stop 'Invalid RS routing state'
        write (budget_unit, '(i0,3(1x,es25.16),1x,i0,2(1x,es25.16))') i_step, max_error, domain_error, &
            & sum(state%current_water_volume), maxloc(abs(residual), 1), sum(abs(residual)), external_error
        write (output_unit) state%inertial_q, state%water_surface_elevation, state%current_water_volume, &
            & state%water_depth, state%current_flooded_area
        if (coefficients%connections%count > 0) write (output_unit) state%connections%discharge
        write (flux_unit) diagnostics%river%channel_forward_volume, diagnostics%river%channel_reverse_volume, &
            & diagnostics%river%lateral_forward_volume, diagnostics%river%lateral_reverse_volume
    end do
    close (output_unit)
    close (flux_unit)
    close (budget_unit)
    close (forcing_unit)
    close (boundary_unit)
    call set_clock( &
        & last)
    call write_hotstart( &
        & clock, &
        & io, &
        & basin, &
        & channels, &
        & weather, &
        & water, &
        & canopy, &
        & stores, &
        & coefficients, &
        & exchange, &
        & state)
    close (io_unit_log)

contains

    subroutine set_clock( &
        & completed_intervals)
        integer, intent(in) :: completed_intervals
        clock%julian_day = origin + real(completed_intervals, real64)*real(settings%model_timestep, real64)/86400
        call convert_julian_day_to_calendar( &
            & clock%julian_day, &
            & clock%year, &
            & clock%month, &
            & clock%day, &
            & clock%hour, &
            & clock%minute)
    end subroutine set_clock
end program rs_routing_driver
