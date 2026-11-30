module river_muskingum_cunge

    use, intrinsic :: iso_fortran_env, only: int32, real64
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use river_prescribed_boundary, only: &
        & boundary_value, &
        & boundary_integral
    use river_types, only: &
        & boundary_discharge, &
        & series_constant, &
        & routing_options
    implicit none
    private
    public :: calculate_muskingum_cunge_parameters, initialize_muskingum_cunge_routing, &
        & route_muskingum_cunge_network
    public :: validate_muskingum_boundaries

contains

    subroutine initialize_muskingum_cunge_routing( &
        & basin, &
        & channels, &
        & river_coefficients, &
        & boundaries, &
        & exchange, &
        & hydraulics)

        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & river_parameters, &
            & river_boundaries, &
            & land_river_exchange, &
            & river_state

        implicit none

        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(in) :: river_coefficients
        type(river_boundaries), intent(in) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics

        integer(int32) :: i_catch    ! catchment index [1]
        integer(int32) :: i_down     ! downstream-catchment index [1]
        integer :: index
        real(real64) :: storage
        real(real64) :: k
        real(real64) :: c1
        real(real64) :: c2
        real(real64) :: c3
        real(real64) :: total
        real(real64) :: fractions(3)
        real(real64) :: initial_components(3,basin%catchment_count)
        real(real64) :: r            ! catchment runoff entering the river [m3/s]
        real(real64) :: q            ! routed river discharge [m3/s]

        associate ( &
            & q_in => hydraulics%incoming_q_current, &                           ! incoming discharge current [m3/s]
            & f_bas_in => hydraulics%incoming_groundwater_fraction_current, &    ! incoming groundwater fraction current [1]
            & f_int_in => hydraulics%incoming_subsurface_fraction_current, &     ! incoming subsurface fraction current [1]
            & f_sup_in => hydraulics%incoming_surface_fraction_current, &        ! incoming surface fraction current [1]
            & q_in_prev => hydraulics%incoming_q_previous, &                     ! incoming discharge previous [m3/s]
            & q_out_prev => hydraulics%outgoing_q_previous, &                    ! outgoing discharge previous [m3/s]
            & q_out => hydraulics%outgoing_q_current, &                          ! outgoing discharge current [m3/s]
            & q_init => hydraulics%initial_river_q, &                            ! initial river discharge [m3/s]
            & q_up_bc => hydraulics%incoming_q_boundary, &                       ! incoming discharge boundary [m3/s]
            & q_down_bc => hydraulics%outgoing_q_boundary, &                     ! outgoing discharge boundary [m3/s]
            & q_lat_prev => exchange%catchment_q_previous, &    ! catchment discharge previous [m3/s]
            & q_lat => exchange%catchment_q_current, &          ! catchment discharge current [m3/s]
            & q_bas => exchange%groundwater_q, &                ! groundwater discharge [m3/s]
            & q_int => exchange%subsurface_q, &                 ! subsurface discharge [m3/s]
            & q_sup => exchange%surface_q, &                    ! surface discharge [m3/s]
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & downstream => basin%downstream_catchment, &
            & n_musk => river_coefficients%muskingum_reach_count)    ! muskingum reach count [1]


            initial_components = 0
            q_in = 0.0
            f_bas_in = 0.0
            f_int_in = 0.0
            f_sup_in = 0.0
            q_in_prev = 0.0
            q_out_prev = 0.0
            q_out = 0.0
            q_lat_prev = 0.0
            q_lat = 0.0
            q_init = 0.0
            q_up_bc = 0.0
            q_down_bc = 0.0

            do i_catch = 1, n_catch
                r = q_bas(i_catch) + q_int(i_catch) + q_sup(i_catch)
                q_lat(i_catch) = r
                q_lat_prev(i_catch) = r
                initial_components(:,i_catch) = initial_components(:,i_catch) +[q_bas(i_catch),q_int(i_catch),q_sup(i_catch)]
                q = q_in(i_catch)+r
                q_in(i_catch) = q
                q_out(i_catch) = q
                i_down = downstream(i_catch)
                if (i_down > 0) then
                    q_in(i_down) = q_in(i_down)+q
                    initial_components(:,i_down) = initial_components(:,i_down)+initial_components(:,i_catch)
                end if
                fractions = [1.0_real64,0.0_real64,0.0_real64]
                if (q > 0) fractions = initial_components(:,i_catch)/q
                f_bas_in(i_catch) = fractions(1)
                f_int_in(i_catch) = fractions(2)
                f_sup_in(i_catch) = fractions(3)
                hydraulics%outgoing_groundwater_fraction_current(i_catch) = fractions(1)
                hydraulics%outgoing_subsurface_fraction_current(i_catch) = fractions(2)
                hydraulics%outgoing_surface_fraction_current(i_catch) = fractions(3)

            end do
            hydraulics%groundwater_routing_volume = 0
            hydraulics%subsurface_routing_volume = 0
            hydraulics%surface_routing_volume = 0
            do i_catch = 1, n_catch
                if (river_coefficients%routing_method(i_catch) /= 0 .or. n_musk(i_catch) == 0) cycle
                call mc_coefficients( &
                    & channels, &
                    & river_coefficients, &
                    & i_catch, &
                    & k, &
                    & c1, &
                    & c2, &
                    & c3)
                total = sum(initial_components(:,i_catch))
                fractions = [1.0_real64, 0.0_real64, 0.0_real64]
                if (total > 0) fractions = initial_components(:,i_catch)/total
                storage = k*n_musk(i_catch)*q_in(i_catch)
                hydraulics%groundwater_routing_volume(i_catch) = storage*fractions(1)
                hydraulics%subsurface_routing_volume(i_catch) = storage*fractions(2)
                hydraulics%surface_routing_volume(i_catch) = storage*fractions(3)
            end do
            q_out_prev = q_out
            q_in_prev = q_in
            do i_catch = 1, n_catch
                q_init(i_catch, :) = q_in(i_catch)
                q_up_bc(i_catch, :) = q_in(i_catch)
                q_down_bc(i_catch, :) = q_out(i_catch)
            end do
        end associate
    end subroutine initialize_muskingum_cunge_routing

    subroutine calculate_muskingum_cunge_parameters( &
        & settings, &
        & basin, &
        & channels, &
        & river_coefficients, &
        & routing_settings)

        use configuration_types, only: &
            & run_settings, &
            & max_muskingum_reach_count
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & river_parameters

        implicit none

        type(routing_options), intent(in) :: routing_settings
        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(inout) :: river_coefficients

        integer(int32) :: i_catch          ! catchment index [1]
        integer(int32) :: n_step           ! routing-substep count [1]
        integer(int32) :: n_reach          ! routing-reach count [1]
        real(real64) :: c_factor           ! celerity coefficient [1]
        real(real64) :: dt_model           ! model timestep [s]
        real(real64) :: dt_route           ! routing timestep [s]
        real(real64) :: dx_ideal           ! ideal reach length [m]
        real(real64) :: dispersion_term    ! Fread reach-length dispersion factor [1]
        real(real64) :: q_ref              ! reference river discharge [m3/s]
        real(real64) :: b_river            ! river width [m]
        real(real64) :: slope              ! river slope [1]
        real(real64) :: l_total            ! total river length [m]
        real(real64) :: celerity           ! wave celerity [m/s]
        real(real64) :: roughness          ! Manning roughness [s/m^(1/3)]

        associate ( &
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & order => basin%catchment_order, &      ! catchment order [1]
            & q_ref_all => river_coefficients%reference_q, &           ! reference discharge [m3/s]
            & dt_musk => river_coefficients%muskingum_timestep, &      ! muskingum timestep [s]
            & n_musk => river_coefficients%muskingum_reach_count, &    ! muskingum reach count [1]
            & c_wave => river_coefficients%wave_celerity, &            ! wave celerity [m/s]
            & s_chan => channels%river_slope, &
            & b_chan => channels%river_width, &     ! river width [m]
            & n_chan => channels%n_manning, &       ! Manning roughness [s/m^(1/3)]
            & l_chan => channels%river_length, &    ! river length [km]
            & dt_model_in => settings%model_timestep)    ! model timestep [s]

            do i_catch = 1, n_catch
                if (order(i_catch) > 1) then
                    q_ref = q_ref_all(i_catch)
                    slope = s_chan(i_catch)
                    b_river = b_chan(i_catch)
                    roughness = n_chan(i_catch)
                    l_total = l_chan(i_catch)*1000.
                    dt_model = dt_model_in
                    n_step = routing_settings%muskingum_substep_count
                    dt_route = dt_model/n_step

                    c_factor = 1.67*slope**0.3/roughness**0.6
                    celerity = c_factor*(q_ref/b_river)**0.4
                    ! Fread's ideal reach length (Flow Routing, Handbook of Hydrology, 1992).
                    dispersion_term = (1 + 1.5*(q_ref/b_river)/(celerity**2*slope*dt_route))**0.5
                    dx_ideal = 0.5*celerity*dt_route*(1 + dispersion_term)
                    n_reach = nint(l_total/dx_ideal)
                    n_reach = max(n_reach, 1)
                    if (n_reach .gt. max_muskingum_reach_count) then
                        write (*, *) i_catch
                        write (*, *) 'ntrech number greater then', max_muskingum_reach_count, &
                            & ' in parcunge subroutine!!!'
                        error stop 'ntrech number greater than NUMUSK in parcunge'
                    end if
                    dt_musk(i_catch) = dt_route
                    n_musk(i_catch) = n_reach
                    c_wave(i_catch) = celerity

                else
                    dt_musk(i_catch) = 0.0
                    n_musk(i_catch) = 0
                end if

            end do
        end associate
    end subroutine calculate_muskingum_cunge_parameters

    subroutine validate_muskingum_boundaries( &
        & coefficients, &
        & data)
        use river_types, only: &
            & river_parameters, &
            & boundary_data
        type(river_parameters), intent(in) :: coefficients
        type(boundary_data), intent(in) :: data
        integer :: index
        if (.not. data%enabled) return
        do index = 1,size(data%definitions)
            if (coefficients%routing_method(data%definitions(index)%catchment) /= 0) cycle
            call validate_mc_boundary( &
                & data, &
                & index)
        end do
    end subroutine validate_muskingum_boundaries

    subroutine validate_mc_boundary( &
        & data, &
        & index)
        use river_types, only: boundary_data
        type(boundary_data), intent(in) :: data
        integer, intent(in) :: index
        associate ( &
            & definition => data%definitions(index))
            if (definition%condition /= boundary_discharge) error stop 'Muskingum-Cunge supports discharge boundaries only'
            if (definition%mode == series_constant) then
                if (definition%constant_value < 0) error stop 'Muskingum-Cunge boundary discharge must be nonnegative'
            else
                if (any(data%series(definition%series_index)%value < 0)) &
                    & error stop 'Muskingum-Cunge boundary discharge must be nonnegative'
            end if
        end associate
    end subroutine validate_mc_boundary

    subroutine mc_coefficients( &
        & channels, &
        & coefficients, &
        & catchment, &
        & k, &
        & c1, &
        & c2, &
        & c3, &
        & storage_weight)
        use geometry_types, only: river_geometry
        use river_types, only: river_parameters
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(in) :: coefficients
        integer, intent(in) :: catchment
        real(real64), intent(out) :: k
        real(real64), intent(out) :: c1
        real(real64), intent(out) :: c2
        real(real64), intent(out) :: c3
        real(real64), intent(out), optional :: storage_weight
        real(real64) :: dx
        real(real64) :: x
        real(real64) :: dt
        real(real64) :: denominator
        real(real64) :: reference
        real(real64) :: width
        real(real64) :: slope
        real(real64) :: celerity
        dx = channels%river_length(catchment)*1000.0/coefficients%muskingum_reach_count(catchment)
        dt = coefficients%muskingum_timestep(catchment)
        k = dx/coefficients%wave_celerity(catchment)
        reference = coefficients%reference_q(catchment)
        width = channels%river_width(catchment)
        slope = channels%river_slope(catchment)
        celerity = coefficients%wave_celerity(catchment)
        x = 0.5*(1.0-reference/(width*slope*celerity*dx))
        if (x < 0.2) then
            x = 0.2
            k = dt/(3.125*x**1.25)
        elseif (x >= 0.5) then
            x = 0.5
            k = dt
        end if
        ! Nonnegative routing coefficients require this interval for the existing dt and X.
        ! Adjusting K changes effective wave travel time and is part of parameter selection.
        k = min(max(k,dt/(2*(1-x))),dt/(2*x))
        denominator = 2*k*(1-x)+dt
        c1 = (2*k*x+dt)/denominator
        c2 = (dt-2*k*x)/denominator
        c3 = (2*k*(1-x)-dt)/denominator
        if (.not. all(ieee_is_finite([c1,c2,c3])) .or. min(c1,c2,c3) < -128*epsilon(k) &
            & .or. abs(c1+c2+c3-1) > 128*epsilon(k)) error stop 'Invalid Muskingum-Cunge routing coefficients'
        c1 = max(c1,0.0_real64)
        c2 = max(c2,0.0_real64)
        c3 = max(c3,0.0_real64)
        if (present(storage_weight)) storage_weight = x
    end subroutine mc_coefficients

    subroutine route_muskingum_cunge_network( &
        & settings, &
        & basin, &
        & channels, &
        & river_coefficients, &
        & boundaries, &
        & exchange, &
        & hydraulics, &
        & flow_diagnostics, &
        & i_model_step, &
        & routing_settings)
        use configuration_types, only: run_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & river_parameters, &
            & river_boundaries, &
            & land_river_exchange, &
            & river_state
        use diagnostics_types, only: river_diagnostics
        type(routing_options), intent(in) :: routing_settings
        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(in) :: river_coefficients
        type(river_boundaries), intent(in) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(river_diagnostics), intent(inout) :: flow_diagnostics
        integer(int32), intent(in) :: i_model_step
        integer :: catchment
        integer :: downstream
        integer :: step
        integer :: count
        integer :: boundary
        integer :: index
        integer :: reaches
        integer :: boundary_index(basin%catchment_count)
        real(real64) :: duration
        real(real64) :: dt
        real(real64) :: start
        real(real64) :: finish
        real(real64) :: q
        real(real64) :: previous
        real(real64) :: k
        real(real64) :: c1
        real(real64) :: c2
        real(real64) :: c3
        real(real64) :: x
        real(real64) :: roundoff
        real(real64) :: local(3)
        real(real64) :: fractions(3)
        real(real64) :: stores(3)
        real(real64) :: input_components(3)
        real(real64) :: output_components(3)
        real(real64) :: available
        real(real64) :: requested
        real(real64) :: accepted
        real(real64) :: factor
        real(real64) :: loss
        real(real64) :: inflow
        real(real64) :: outflow
        real(real64) :: h
        real(real64) :: h_next
        real(real64) :: tolerance
        real(real64), allocatable :: left(:,:)
        real(real64), allocatable :: right(:,:)
        real(real64), allocatable :: component_in(:,:,:)
        real(real64), allocatable :: output_volume(:)
        real(real64), allocatable :: output_fractions(:,:)
        real(real64), allocatable :: method_storage(:)

        duration = settings%model_timestep
        count = routing_settings%muskingum_substep_count
        if (count < 1) error stop 'Invalid Muskingum-Cunge routing timestep'
        dt = duration/count
        allocate (left(count,basin%catchment_count))
        allocate (right(count,basin%catchment_count))
        allocate (component_in(3,count,basin%catchment_count))
        allocate (output_volume(count))
        allocate (output_fractions(3,count))
        allocate (method_storage(count))
        left = 0
        right = 0
        component_in = 0
        boundary_index = 0
        if (boundaries%prescribed%enabled) then
            do index = 1, size(boundaries%prescribed%definitions)
                boundary_index(boundaries%prescribed%definitions(index)%catchment) = index
            end do
        end if
        hydraulics%incoming_q_previous = hydraulics%incoming_q_current
        hydraulics%outgoing_q_previous = hydraulics%outgoing_q_current
        hydraulics%incoming_q_current = 0
        hydraulics%outgoing_q_current = 0
        hydraulics%incoming_q_boundary = 0
        hydraulics%outgoing_q_boundary = 0
        do catchment = 1, basin%catchment_count
            if (basin%catchment_subbasin(catchment) < settings%first_subbasin .or. &
                & basin%catchment_subbasin(catchment) > settings%last_subbasin) cycle
            if (river_coefficients%routing_method(catchment) /= 0) cycle
            local = [exchange%groundwater_q(catchment), exchange%subsurface_q(catchment), exchange%surface_q(catchment)]
            previous = exchange%catchment_q_current(catchment)
            exchange%catchment_q_previous(catchment) = previous
            exchange%catchment_q_current(catchment) = sum(local)
            fractions = [1.0_real64, 0.0_real64, 0.0_real64]
            if (sum(local) > 0) fractions = local/sum(local)
            do step = 1, count
                left(step,catchment) = left(step,catchment)+previous+(step-1)*(sum(local)-previous)/count
                right(step,catchment) = right(step,catchment)+previous+step*(sum(local)-previous)/count
                component_in(:,step,catchment) = component_in(:,step,catchment) &
                    & + fractions*dt*(previous+(step-0.5_real64)*(sum(local)-previous)/count)
            end do
            hydraulics%incoming_q_current(catchment) = right(count,catchment)
            do step = 1, count
                hydraulics%incoming_q_boundary(catchment,step) = left(step,catchment)
            end do
            hydraulics%incoming_q_boundary(catchment,count+1) = right(count,catchment)
            stores = [hydraulics%groundwater_routing_volume(catchment), &
                & hydraulics%subsurface_routing_volume(catchment), hydraulics%surface_routing_volume(catchment)]
            boundary = boundary_index(catchment)
            reaches = river_coefficients%muskingum_reach_count(catchment)
            if (reaches > 0) then
                call mc_coefficients( &
                    & channels, &
                    & river_coefficients, &
                    & catchment, &
                    & k, &
                    & c1, &
                    & c2, &
                    & c3, &
                    & x)
                call route_muskingum_cunge( &
                    & exchange, &
                    & hydraulics, &
                    & catchment, &
                    & hydraulics%outgoing_q_previous(catchment), &
                    & q, &
                    & reaches, &
                    & count, &
                    & c1, &
                    & c2, &
                    & c3, &
                    & left(:,catchment), &
                    & right(:,catchment), &
                    & k, &
                    & x, &
                    & method_storage)
            else
                hydraulics%outgoing_q_boundary(catchment,1) = hydraulics%outgoing_q_previous(catchment)
                do step = 1, count
                    hydraulics%outgoing_q_boundary(catchment,step+1) = right(step,catchment)
                end do
            end if
            do step = 1, count
                ! The kernel bounds evaporation separately at each input trace.
                inflow = 0.5_real64*dt*(left(step,catchment)+right(step,catchment))
                loss = 0
                if (reaches > 0) loss = 0.5_real64*dt*(min(left(step,catchment), &
                    & exchange%open_water_evaporation_q(catchment))+min(right(step,catchment), &
                    & exchange%open_water_evaporation_q(catchment)))
                input_components = component_in(:,step,catchment)
                if (inflow > 0) input_components = input_components*(inflow-loss)/inflow
                stores = stores+input_components
                available = sum(stores)
                tolerance = 128*epsilon(available)*max(1.0_real64, sum(abs(stores)), inflow)
                if (any(stores < -tolerance)) error stop 'Negative Muskingum-Cunge component storage before transfer'
                stores = max(stores,0.0_real64)
                start = (i_model_step-1)*duration+(step-1)*dt
                finish = start+dt
                if (boundary > 0) then
                    requested = boundary_integral(boundaries%prescribed,boundary,start,finish)
                    accepted = min(requested, max(available,0.0_real64))
                    factor = 1
                    if (requested > 0) factor = accepted/requested
                    q = factor*boundary_value(boundaries%prescribed,boundary,finish)
                    hydraulics%outgoing_q_boundary(catchment,step+1) = q
                    if (step == 1) hydraulics%outgoing_q_boundary(catchment,1) = &
                        & hydraulics%outgoing_q_previous(catchment)
                    flow_diagnostics%requested_volume(boundary) = flow_diagnostics%requested_volume(boundary)+requested
                    flow_diagnostics%accepted_volume(boundary) = flow_diagnostics%accepted_volume(boundary)+accepted
                    flow_diagnostics%unmet_volume(boundary) = flow_diagnostics%unmet_volume(boundary)+requested-accepted
                    output_volume(step) = accepted
                else
                    output_volume(step) = 0.5_real64*dt*(hydraulics%outgoing_q_boundary(catchment,step) &
                        & +hydraulics%outgoing_q_boundary(catchment,step+1))
                end if
                fractions = [1.0_real64,0.0_real64,0.0_real64]
                if (available > 0) fractions = stores/available
                output_fractions(:,step) = fractions
                output_components = fractions*output_volume(step)
                stores = stores-output_components
                if (boundary == 0 .and. reaches > 0) then
                    roundoff = method_storage(step)-sum(stores)
                    if (abs(roundoff) > tolerance) then
                        write(*,*) 'MC storage identity error: catchment, segment, component m3, recurrence m3', &
                            & catchment,step,sum(stores),method_storage(step)
                        error stop 'Material Muskingum-Cunge storage identity error'
                    end if
                    flow_diagnostics%routing_roundoff_volume = flow_diagnostics%routing_roundoff_volume+roundoff
                    flow_diagnostics%routing_absolute_roundoff_volume = flow_diagnostics%routing_absolute_roundoff_volume &
                        & +abs(roundoff)
                    flow_diagnostics%maximum_routing_roundoff_volume = &
                        & max(flow_diagnostics%maximum_routing_roundoff_volume,abs(roundoff))
                    stores = fractions*method_storage(step)
                end if
                if (any(stores < -tolerance)) then
                    write(*,*) 'MC water-budget error: catchment, segment, available m3, outgoing m3', &
                        & catchment,step,available,output_volume(step)
                    if (reaches > 0) write(*,*) 'MC coefficients K,c1,c2,c3:',k,c1,c2,c3
                    error stop 'Material negative Muskingum-Cunge routing storage'
                end if
                stores = max(stores,0.0_real64)
            end do
            flow_diagnostics%channel_forward_volume(catchment) = sum(output_volume)
            flow_diagnostics%routing_transferred_volume = flow_diagnostics%routing_transferred_volume + sum(output_volume)
            q = hydraulics%outgoing_q_boundary(catchment, count + 1)
            if (boundary > 0) then
                ! Interior discharge/routing history remains the natural recurrence; only the
                ! controlled outgoing face endpoint is replaced. Component stores own water.
                hydraulics%initial_river_q(catchment,max(1,reaches+1)) = q
            end if
            hydraulics%groundwater_routing_volume(catchment) = stores(1)
            hydraulics%subsurface_routing_volume(catchment) = stores(2)
            hydraulics%surface_routing_volume(catchment) = stores(3)
            hydraulics%outgoing_q_current(catchment) = q
            hydraulics%inertial_q(catchment) = q
            hydraulics%outgoing_groundwater_fraction_current(catchment) = fractions(1)
            hydraulics%outgoing_subsurface_fraction_current(catchment) = fractions(2)
            hydraulics%outgoing_surface_fraction_current(catchment) = fractions(3)
            downstream = basin%downstream_catchment(catchment)
            if (downstream > 0) then
                do step = 1, count
                    if (boundary > 0) then
                        left(step,downstream) = left(step,downstream)+output_volume(step)/dt
                        right(step,downstream) = right(step,downstream)+output_volume(step)/dt
                    else
                        left(step,downstream) = left(step,downstream)+hydraulics%outgoing_q_boundary(catchment,step)
                        right(step,downstream) = right(step,downstream)+hydraulics%outgoing_q_boundary(catchment,step+1)
                    end if
                    component_in(:,step,downstream) = component_in(:,step,downstream) +output_fractions(:,step)*output_volume(step)
                end do
            end if
            flow_diagnostics%incremental_q(catchment) = sum(local)
            flow_diagnostics%groundwater_q(catchment) = local(1)
            hydraulics%flow_velocity(catchment) = 0
            if (q > 0) then
                h = 3
                do
                    ! Log-space inversion preserves positive depth when q*n underflows near dry flow.
                    h_next = exp(0.6_real64*(log(q)+log(real(channels%n_manning(catchment),real64)) &
                        & -0.5_real64*log(real(channels%river_slope(catchment),real64))) &
                        & +0.4_real64*log(real(channels%river_width(catchment),real64)+2*h) &
                        & -log(real(channels%river_width(catchment),real64)))
                    if (abs(h_next-h) < 0.005) exit
                    h = h_next
                end do
                if (h_next > 0) hydraulics%flow_velocity(catchment) = q/(h_next*real(channels%river_width(catchment),real64))
            end if
        end do
    end subroutine route_muskingum_cunge_network

    subroutine route_muskingum_cunge( &
        & exchange, &
        & hydraulics, &
        & i_catch, &
        & q_in, &
        & q_out, &
        & n_reach, &
        & n_step, &
        & c_up_prev, &
        & c_up_curr, &
        & c_down_prev, &
        & input_left, &
        & input_right, &
        & travel_time, &
        & storage_weight, &
        & storage_profile)

        use river_types, only: &
            & land_river_exchange, &
            & river_state
        use configuration_types, only: &
            & max_muskingum_reach_count

        implicit none

        type(land_river_exchange), intent(in) :: exchange
        type(river_state), intent(inout) :: hydraulics

        integer(int32), intent(in) :: i_catch      ! catchment index [1]
        integer(int32), intent(in) :: n_reach      ! routing-reach count [1]
        integer(int32), intent(in) :: n_step       ! routing-substep count [1]
        real(real64), intent(in) :: q_in           ! upstream river discharge [m3/s]
        real(real64), intent(in) :: c_up_prev      ! previous upstream-flow coefficient [1]
        real(real64), intent(in) :: c_up_curr      ! current upstream-flow coefficient [1]
        real(real64), intent(in) :: c_down_prev    ! previous downstream-flow coefficient [1]
        real(real64), intent(out) :: q_out         ! downstream routed river discharge [m3/s]
        real(real64), intent(in) :: input_left(n_step)
        real(real64), intent(in) :: input_right(n_step)
        real(real64), intent(in) :: travel_time
        real(real64), intent(in) :: storage_weight
        real(real64), intent(out) :: storage_profile(n_step)
        integer(int32) :: i_step
        integer(int32) :: i_reach

        real(real64), allocatable :: q(:, :)       ! reach river-discharge array [m3/s]
        real(real64) :: tolerance
        real(real64) :: q_next                     ! routed river discharge at the next reach and timestep [m3/s]
        associate ( &
            & q_down_bc => hydraulics%outgoing_q_boundary, &    ! outgoing discharge boundary [m3/s]
            & q_init => hydraulics%initial_river_q, &           ! initial river discharge [m3/s]
            & q_evap => exchange%open_water_evaporation_q)    ! open water evaporation discharge [m3/s]

            allocate (q(n_reach + 1, n_step + 1))

            if (n_reach > max_muskingum_reach_count) stop &
                & 'MUITOS SUBTRECHOS NA ROTINA MUSK'

            q = 0.0
            q_down_bc(i_catch, 1) = q_in

            !Initial conditions
            do i_reach = 1, n_reach + 1
                q(i_reach, 1) = q_init(i_catch, i_reach)
            end do

            do i_step = 1, n_step
                q(1,i_step+1) = max(input_right(i_step)-q_evap(i_catch),0.0_real64)
                do i_reach = 1, n_reach
                    if (i_reach == 1) then
                        q_next = max(input_left(i_step)-q_evap(i_catch),0.0_real64)
                        q_next = c_up_prev*q_next &
                            & +c_up_curr*max(input_right(i_step)-q_evap(i_catch),0.0_real64) &
                            & +c_down_prev*q(i_reach+1,i_step) &
                            & +0.5_real64*(c_up_prev-c_up_curr)*(q(1,i_step) &
                            & -max(input_left(i_step)-q_evap(i_catch),0.0_real64))
                    else
                        q_next = c_up_prev*q(i_reach,i_step)+c_up_curr*q(i_reach,i_step+1) +c_down_prev*q(i_reach+1,i_step)
                    end if
                    q(i_reach + 1, i_step + 1) = q_next
                    tolerance = 128*epsilon(q_next)*max(1.0_real64,maxval(abs(q(:,i_step))), &
                        & abs(input_left(i_step)),abs(input_right(i_step)))
                    if (q_next < -tolerance) then
                        write(*,*) 'Negative MC discharge: catchment, reach, segment, Q, coefficients', &
                            & i_catch,i_reach,i_step,q_next,c_up_prev,c_up_curr,c_down_prev
                        error stop 'Material negative Muskingum-Cunge discharge'
                    end if
                    if (q_next < 0) q(i_reach+1,i_step+1) = 0
                end do
                storage_profile(i_step) = travel_time*(storage_weight*sum(q(1:n_reach,i_step+1)) &
                    & +(1-storage_weight)*sum(q(2:n_reach+1,i_step+1)))
                !Save output flows (all stretches and times)
                q_down_bc(i_catch, i_step + 1) = q(n_reach + 1, i_step + 1)
            end do

            !Save Initial Condition values to next Muskingum-Cunge simulation
            q_init(i_catch, 1) = max(input_right(n_step)-q_evap(i_catch),0.0_real64)
            do i_reach = 2, n_reach + 1
                q_init(i_catch, i_reach) = q(i_reach, n_step + 1)
            end do

            ! Save last downstream value. This value is returned to route_muskingum_cunge_network
            ! SUBROUTINE.
            q_out = q(n_reach + 1, n_step + 1)

            deallocate (q)
        end associate
    end subroutine route_muskingum_cunge

end module river_muskingum_cunge
