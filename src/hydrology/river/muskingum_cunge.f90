module river_muskingum_cunge

    use, intrinsic :: iso_fortran_env, only: int32, real64
    implicit none
    private
    public :: calculate_muskingum_cunge_parameters, initialize_muskingum_cunge_routing, &
        & route_muskingum_cunge_network

contains

    subroutine initialize_muskingum_cunge_routing( &
        & basin, &
        & river_coefficients, &
        & boundaries, &
        & exchange, &
        & hydraulics)

        use geometry_types, only: &
            & catchment_geometry
        use river_types, only: &
            & river_parameters, &
            & river_boundaries, &
            & land_river_exchange, &
            & river_state

        implicit none

        type(catchment_geometry), intent(in) :: basin
        type(river_parameters), intent(in) :: river_coefficients
        type(river_boundaries), intent(in) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics

        ! Symbols:
        ! i_catch catchment index [1]
        ! i_down  downstream-catchment index [1]
        ! i_subst substitution index [1]
        ! r       catchment runoff entering the river [m3/s]
        ! q       routed river discharge [m3/s]
        integer(int32) :: i_catch
        integer(int32) :: i_down
        integer(int32) :: i_subst
        real(real64) :: r
        real(real64) :: q

        hydraulics%incoming_q_current = 0.0
        hydraulics%incoming_groundwater_fraction_current = 0.0
        hydraulics%incoming_subsurface_fraction_current = 0.0
        hydraulics%incoming_surface_fraction_current = 0.0
        hydraulics%incoming_q_previous = 0.0
        hydraulics%outgoing_q_previous = 0.0
        hydraulics%outgoing_q_current = 0.0
        exchange%catchment_q_previous = 0.0
        exchange%catchment_q_current = 0.0
        hydraulics%initial_river_q = 0.0
        hydraulics%incoming_q_boundary = 0.0
        hydraulics%outgoing_q_boundary = 0.0

        do i_catch = 1, basin%catchment_count
            r = exchange%groundwater_q(i_catch) + exchange%subsurface_q(i_catch) + exchange%surface_q(i_catch)
            exchange%catchment_q_current(i_catch) = r
            exchange%catchment_q_previous(i_catch) = r
            if (river_coefficients%muskingum_reach_count(i_catch) .gt. 0) then
                q = hydraulics%incoming_q_current(i_catch) + r
                hydraulics%incoming_q_current(i_catch) = q
                hydraulics%outgoing_q_current(i_catch) = q
                i_down = basin%downstream_catchment(i_catch)
                if (i_down > 0) hydraulics%incoming_q_current(i_down) = hydraulics%incoming_q_current(i_down) + q
            else
                q = r
                hydraulics%outgoing_q_current(i_catch) = q
                hydraulics%incoming_q_current(i_catch) = q
                i_down = basin%downstream_catchment(i_catch)
                if (i_down > 0) hydraulics%incoming_q_current(i_down) = hydraulics%incoming_q_current(i_down) + q
            end if
            do i_subst = 1, boundaries%substitution_count
                if (i_catch == boundaries%substitution_catchment(i_subst)) then
                    hydraulics%incoming_q_current(i_down) = boundaries%substituted_q(i_subst, 1)
                    exit
                end if
            end do
        end do
        hydraulics%outgoing_q_previous = hydraulics%outgoing_q_current
        hydraulics%incoming_q_previous = hydraulics%incoming_q_current
        do i_catch = 1, basin%catchment_count
            hydraulics%initial_river_q(i_catch, :) = hydraulics%incoming_q_current(i_catch)
            hydraulics%incoming_q_boundary(i_catch, :) = hydraulics%incoming_q_current(i_catch)
            hydraulics%outgoing_q_boundary(i_catch, :) = hydraulics%outgoing_q_current(i_catch)
        end do
    end subroutine initialize_muskingum_cunge_routing

    subroutine calculate_muskingum_cunge_parameters( &
        & settings, &
        & basin, &
        & channels, &
        & river_coefficients)

        use configuration_types, only: &
            & run_settings, &
            & max_muskingum_reach_count
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & river_parameters

        implicit none

        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(inout) :: river_coefficients

        ! Symbols:
        ! i_catch       catchment index [1]
        ! q_ref      reference river discharge [m3/s]
        ! celerity   wave celerity [m/s]
        ! c_factor   celerity coefficient [1]
        ! dt_model   model timestep [s]
        ! dt_route   routing timestep [s]
        ! dx_ideal   ideal reach length [m]
        ! l_total    total river length [m]
        ! b_river    river width [m]
        ! slope      river slope [1]
        ! roughness  Manning roughness [s/m^(1/3)]
        ! n_reach    routing-reach count [1]
        ! n_step     routing-substep count [1]
        integer(int32) :: i_catch
        integer(int32) :: n_step
        integer(int32) :: n_reach
        real(real64) :: c_factor
        real(real64) :: dt_model
        real(real64) :: dt_route
        real(real64) :: dx_ideal
        real(real64) :: q_ref
        real(real64) :: b_river
        real(real64) :: slope
        real(real64) :: l_total
        real(real64) :: celerity
        real(real64) :: roughness

        do i_catch = 1, basin%catchment_count
            if (basin%catchment_order(i_catch) > 1) then
                ! Unit-Catchmento order
                q_ref = river_coefficients%reference_q(i_catch)
                slope = channels%river_slope(i_catch)
                b_river = channels%river_width(i_catch)
                roughness = channels%n_manning(i_catch)
                l_total = channels%river_length(i_catch)*1000.
                dt_model = settings%model_timestep
                n_step = 24.
                dt_route = dt_model/n_step

                c_factor = 1.67*slope**0.3/roughness**0.6
                celerity = c_factor*(q_ref/b_river)**0.4
                ! Ideal dx_ideal using Fread Equation - Fread(1992) Flow Routing, in
                ! Handbook of Hydrology, Maidment
                dx_ideal = 0.5*celerity*dt_route*(1 + (1 + 1.5*(q_ref/b_river)/(celerity**2*slope*dt_route))**0.5)
                !To meters
                n_reach = nint(l_total/dx_ideal)
                !Calculates n_reach number
                n_reach = max(n_reach, 1)
                if (n_reach .gt. max_muskingum_reach_count) then
                    write (*, *), i_catch
                    write (*, *) 'ntrech number greater then', max_muskingum_reach_count, &
                        & ' in parcunge subroutine!!!'
                    error stop 'ntrech number greater than NUMUSK in parcunge'
                end if
                river_coefficients%muskingum_timestep(i_catch) = dt_route
                river_coefficients%muskingum_reach_count(i_catch) = n_reach
                river_coefficients%wave_celerity(i_catch) = celerity

            else
                river_coefficients%muskingum_timestep(i_catch) = 0.0
                river_coefficients%muskingum_reach_count(i_catch) = 0
            end if

        end do

        return
    end

    subroutine route_muskingum_cunge_network( &
        & settings, &
        & basin, &
        & channels, &
        & river_coefficients, &
        & boundaries, &
        & exchange, &
        & hydraulics, &
        & flow_diagnostics, &
        & i_model_step)
        !This Sub-Routine calculates the flow routing in drainage network .

        use configuration_types, only: &
            & run_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & river_parameters, &
            & river_boundaries, &
            & land_river_exchange, &
            & river_state
        use diagnostics_types, only: &
            & river_diagnostics

        implicit none

        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(in) :: river_coefficients
        type(river_boundaries), intent(in) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(river_diagnostics), intent(inout) :: flow_diagnostics

        integer(int32), intent(in) :: i_model_step

        ! Symbols:
        ! i_model_step    current model timestep index [1]
        ! i_catch      catchment index [1]
        ! i_sub        subbasin index [1]
        ! i_down       downstream-catchment index [1]
        ! i_step       routing-substep index [1]
        ! i_search     substitution-search index [1]
        ! i_subst      substitution index [1]
        ! r            catchment runoff entering the river [m3/s]
        ! r_groundwater groundwater-runoff discharge [m3/s]
        ! r_subsurface subsurface-runoff discharge [m3/s]
        ! r_surface    surface-runoff discharge [m3/s]
        ! q            routed river discharge [m3/s]
        ! q_prev       previous routed river discharge [m3/s]
        ! q_down       routed discharge entering the downstream catchment [m3/s]
        ! q_boundary   interpolated routing-boundary discharge [m3/s]
        ! q_boundary_change interpolated change in routing-boundary discharge [m3/s]
        ! q_groundwater groundwater component of incoming river discharge [m3/s]
        ! q_subsurface subsurface component of incoming river discharge [m3/s]
        ! q_surface    surface component of incoming river discharge [m3/s]
        ! r_prev       previous catchment runoff entering the river [m3/s]
        ! dx           routing-reach length [m]
        ! k_musk       Muskingum travel-time parameter [s]
        ! dt_route     routing-substep duration [s]
        ! q_ref        reference river discharge [m3/s]
        ! b_river      river width [m]
        ! slope        river slope [1]
        ! celerity     wave celerity [m/s]
        ! x_musk       Muskingum weighting factor [1]
        ! c_up_prev    previous upstream-flow coefficient [1]
        ! c_up_curr    current upstream-flow coefficient [1]
        ! c_down_prev  previous downstream-flow coefficient [1]
        ! c_denom      coefficient denominator [s]
        ! v_route      total routed component volume [m3]
        ! f_groundwater groundwater fraction of routed discharge [1]
        ! f_subsurface subsurface fraction of routed discharge [1]
        ! f_surface    surface fraction of routed discharge [1]
        ! v_groundwater groundwater routing volume [m3]
        ! v_subsurface subsurface routing volume [m3]
        ! v_surface    surface routing volume [m3]
        ! roughness    Manning roughness coefficient [s/m**(1/3)]
        ! depth_discharge_term discharge term in the Manning inversion [m**(8/5)]
        ! depth_geometry_term geometry term in the Manning inversion [m**(2/5)]
        ! i_down       downstream catchment index [1]
        ! h_prev       previous trial flow depth [m]
        ! h_curr       current trial flow depth [m]
        ! n_reach      routing-reach count [1]
        ! n_step       routing-substep count [1]
        ! n_route_steps model-step routing-substep count [1]
        ! i_step       routing-substep index [1]
        integer(int32) :: i_catch
        integer(int32) :: i_sub
        real(real64) :: dx
        !Space-step
        real(real64) :: x_musk
        real(real64) :: k_musk
        real(real64) :: q_ref
        real(real64) :: b_river
        real(real64) :: slope
        real(real64) :: celerity
        real(real64) :: roughness
        real(real64) :: depth_discharge_term
        real(real64) :: depth_geometry_term
        ! Muskingum-Cunge reach parameters.
        real(real64) :: r
        real(real64) :: r_groundwater
        real(real64) :: r_subsurface
        real(real64) :: r_surface
        real(real64) :: q
        real(real64) :: q_prev
        real(real64) :: q_down
        real(real64) :: q_boundary
        real(real64) :: q_boundary_change
        real(real64) :: q_groundwater
        real(real64) :: q_subsurface
        real(real64) :: q_surface
        real(real64) :: r_prev
        real(real64) :: f_groundwater
        real(real64) :: f_subsurface
        real(real64) :: f_surface
        real(real64) :: v_groundwater
        real(real64) :: v_subsurface
        real(real64) :: v_surface
        real(real64) :: dt_route
        real(real64) :: c_denom
        real(real64) :: v_route
        integer(int32) :: i_down
        !Auxiliary variables
        integer(int32) :: n_reach
        integer(int32) :: n_step
        real(real64) :: c_up_prev
        real(real64) :: c_up_curr
        real(real64) :: c_down_prev
        !Muskingum-Cunge coefficients

        real(real64) :: h_prev
        real(real64) :: h_curr
        !To compute velocities

        !Counters
        integer(int32) :: n_route_steps
        integer(int32) :: i_step
        integer(int32) :: i_search
        integer(int32) :: i_subst

        if (river_coefficients%muskingum_timestep(basin%catchment_count) < 0.00001) stop &
            & 'Something wrong in time-step on rede.f90'
        n_route_steps = settings%model_timestep/river_coefficients%muskingum_timestep(basin%catchment_count)

        !Initial conditions: initialize_model_state.f90

        ! Advance the previous/current routing state for this model step.
        do i_catch = 1, basin%catchment_count
            hydraulics%incoming_q_previous(i_catch) = hydraulics%incoming_q_current(i_catch)
            hydraulics%outgoing_q_previous(i_catch) = hydraulics%outgoing_q_current(i_catch)
            hydraulics%incoming_q_current(i_catch) = 0.0
            hydraulics%outgoing_q_current(i_catch) = 0.0
            hydraulics%incoming_groundwater_fraction_previous(i_catch) = hydraulics%incoming_groundwater_fraction_current(i_catch)
            hydraulics%incoming_subsurface_fraction_previous(i_catch) = hydraulics%incoming_subsurface_fraction_current(i_catch)
            hydraulics%incoming_surface_fraction_previous(i_catch) = hydraulics%incoming_surface_fraction_current(i_catch)
            hydraulics%outgoing_groundwater_fraction_previous(i_catch) = hydraulics%outgoing_groundwater_fraction_current(i_catch)
            hydraulics%outgoing_subsurface_fraction_previous(i_catch) = hydraulics%outgoing_subsurface_fraction_current(i_catch)
            hydraulics%outgoing_surface_fraction_previous(i_catch) = hydraulics%outgoing_surface_fraction_current(i_catch)
            exchange%catchment_q_previous(i_catch) = exchange%catchment_q_current(i_catch)
        end do
        hydraulics%incoming_q_boundary = 0.0
        hydraulics%outgoing_q_boundary = 0.0

        do i_catch = 1, basin%catchment_count

            if (boundaries%substitution_enabled(i_catch) == 1) cycle
            ! RP:  Does not compute upstream catchments of replacement catchments

            i_sub = basin%catchment_subbasin(i_catch)

            !code used to calibraton
            if ((i_sub < settings%first_subbasin) .or. (i_sub > settings%last_subbasin)) cycle
            ! Manual controls for specialized calibration

            r_groundwater = exchange%groundwater_q(i_catch)
            r_subsurface = exchange%subsurface_q(i_catch)
            r_surface = exchange%surface_q(i_catch)
            r = r_groundwater + r_subsurface + r_surface
            r_prev = exchange%catchment_q_previous(i_catch)
            b_river = channels%river_width(i_catch)
            slope = channels%river_slope(i_catch)
            roughness = channels%n_manning(i_catch)
            exchange%catchment_q_current(i_catch) = r
            !Total of flow in each catchment

            ! Flag used to HD model:
            if (river_coefficients%routing_method(i_catch) == 1) cycle

            !Catchment with river
            if (river_coefficients%muskingum_reach_count(i_catch) .gt. 0) then

                dt_route = river_coefficients%muskingum_timestep(i_catch)
                dx = channels%river_length(i_catch)*1000./river_coefficients%muskingum_reach_count(i_catch)
                k_musk = dx/river_coefficients%wave_celerity(i_catch)
                q_ref = river_coefficients%reference_q(i_catch)
                celerity = river_coefficients%wave_celerity(i_catch)
                x_musk = 0.5*(1.0 - (q_ref/(b_river*slope*celerity*dx)))

                ! Verify the reach and travel-time parameters:
                ! Enforce the stable Muskingum-Cunge range 0.2 <= x <= 0.5.
                if (x_musk < 0.2) then
                    x_musk = 0.2
                    k_musk = dt_route/(3.125*x_musk**1.25)
                    ! Tucci, equation 4.111
                elseif (x_musk < 0.4) then
                elseif (x_musk < 0.5) then

                else
                    x_musk = 0.5
                    k_musk = dt_route
                end if

                c_denom = 2.*k_musk*(1.-x_musk) + dt_route
                c_up_prev = (2.*k_musk*x_musk + dt_route)/c_denom
                c_up_curr = (dt_route - 2.*k_musk*x_musk)/c_denom
                c_down_prev = (2.*k_musk*(1.-x_musk) - dt_route)/c_denom

                !Lateral inflow are used upstream of same catchment

                !Proportions to Flows
                q = hydraulics%incoming_q_current(i_catch)
                q_groundwater = hydraulics%incoming_groundwater_fraction_current(i_catch)*q
                !underground flow
                q_subsurface = hydraulics%incoming_subsurface_fraction_current(i_catch)*q
                !subsurface flow
                q_surface = hydraulics%incoming_surface_fraction_current(i_catch)*q
                !runoff

                q = q + r
                hydraulics%incoming_q_current(i_catch) = q

                !MUSKINGUM-CUNGE Boundary conditions
                do i_step = 1, n_route_steps + 1
                    q_boundary_change = (i_step - 1)*(r - r_prev)/n_route_steps
                    hydraulics%incoming_q_boundary(i_catch, i_step) = hydraulics%incoming_q_boundary(i_catch, i_step) + r_prev + &
                        & q_boundary_change
                end do

                !Update proportions
                f_groundwater = (q_groundwater + r_groundwater)/q
                f_subsurface = (q_subsurface + r_subsurface)/q
                f_surface = (q_surface + r_surface)/q
                hydraulics%incoming_groundwater_fraction_current(i_catch) = f_groundwater
                hydraulics%incoming_subsurface_fraction_current(i_catch) = f_subsurface
                hydraulics%incoming_surface_fraction_current(i_catch) = f_surface

                !Update volume proportions
                v_groundwater = hydraulics%groundwater_routing_volume(i_catch) + f_groundwater*q*settings%model_timestep
                v_subsurface = hydraulics%subsurface_routing_volume(i_catch) + f_subsurface*q*settings%model_timestep
                v_surface = hydraulics%surface_routing_volume(i_catch) + f_surface*q*settings%model_timestep

                q_prev = hydraulics%outgoing_q_previous(i_catch)
                n_reach = river_coefficients%muskingum_reach_count(i_catch)
                n_step = settings%model_timestep/river_coefficients%muskingum_timestep(i_catch)

                call route_muskingum_cunge( &
                    & exchange, &
                    & hydraulics, &
                    & i_catch, &
                    & q_prev, &
                    & q, &
                    & n_reach, &
                    & n_step, &
                    & c_up_prev, &
                    & c_up_curr, &
                    & c_down_prev)
                hydraulics%outgoing_q_current(i_catch) = q

                !Update volume proportions
                v_route = v_groundwater + v_subsurface + v_surface
                f_groundwater = v_groundwater/v_route
                f_subsurface = v_subsurface/v_route
                f_surface = v_surface/v_route
                hydraulics%outgoing_groundwater_fraction_current(i_catch) = f_groundwater
                hydraulics%outgoing_subsurface_fraction_current(i_catch) = f_subsurface
                hydraulics%outgoing_surface_fraction_current(i_catch) = f_surface
                hydraulics%groundwater_routing_volume(i_catch) = max(0.0, v_groundwater - f_groundwater*q*settings%model_timestep)
                hydraulics%subsurface_routing_volume(i_catch) = max(0.0, v_subsurface - f_subsurface*q*settings%model_timestep)
                hydraulics%surface_routing_volume(i_catch) = max(0.0, v_surface - f_surface*q*settings%model_timestep)

                ! Flows routing in each catchment are used as upstream boundary in downstream
                ! catchment
                i_down = basin%downstream_catchment(i_catch)

                if (i_down > 0) then

                    q_down = hydraulics%incoming_q_current(i_down)
                    q_groundwater = hydraulics%incoming_groundwater_fraction_current(i_down)*q_down
                    !underground flow
                    q_subsurface = hydraulics%incoming_subsurface_fraction_current(i_down)*q_down
                    !subsurface flow
                    q_surface = hydraulics%incoming_surface_fraction_current(i_down)*q_down
                    !runoff

                    q_down = q_down + q
                    hydraulics%incoming_q_current(i_down) = q_down

                    !Muskingum-Cunge boundary condition
                    !Tests if calculated flow must be replaced by flow by file
                    i_subst = 0
                    do i_search = 1, boundaries%substitution_count
                        if (i_model_step > 1 .and. i_catch == boundaries%substitution_catchment(i_search)) then
                            i_subst = i_search
                            exit
                        else
                            i_subst = 0
                        end if
                    end do

                    if (i_subst > 0) then
                        if (boundaries%substituted_q(i_subst, i_model_step) < 0.0) then
                            !Problem in read data
                            !Uses calculated flow
                            do i_step = 1, n_route_steps + 1
                                q_boundary = hydraulics%outgoing_q_boundary(i_catch, i_step)
                                hydraulics%incoming_q_boundary(i_down, i_step) = hydraulics%incoming_q_boundary(i_down, i_step) &
                                    & + q_boundary
                                !update boundary
                            end do
                        else
                            !use flow from file
                            hydraulics%incoming_q_current(i_down) = boundaries%substituted_q(i_subst, i_model_step)
                            q_down = hydraulics%incoming_q_current(i_down)
                            do i_step = 1, n_route_steps + 1
                                !Replaces calculated flow by read flow (from file)
                                q_prev = boundaries%substituted_q(i_subst, i_model_step - 1)
                                q_boundary = boundaries%substituted_q(i_subst, i_model_step)
                                hydraulics%incoming_q_boundary(i_down, i_step) = q_prev + (i_step - 1)*(q_boundary - q_prev)/ &
                                    & n_route_steps
                            end do
                        end if
                    else
                        do i_step = 1, n_route_steps + 1
                            q_boundary = hydraulics%outgoing_q_boundary(i_catch, i_step)
                            hydraulics%incoming_q_boundary(i_down, i_step) = hydraulics%incoming_q_boundary(i_down, i_step) + &
                                & q_boundary
                            !Update boundary
                        end do
                    end if

                    !Update proportions
                    f_groundwater = (q_groundwater + hydraulics%outgoing_groundwater_fraction_current(i_catch)*q)/q_down
                    f_subsurface = (q_subsurface + hydraulics%outgoing_subsurface_fraction_current(i_catch)*q)/q_down
                    f_surface = (q_surface + hydraulics%outgoing_surface_fraction_current(i_catch)*q)/q_down
                    hydraulics%incoming_groundwater_fraction_current(i_down) = f_groundwater
                    hydraulics%incoming_subsurface_fraction_current(i_down) = f_subsurface
                    hydraulics%incoming_surface_fraction_current(i_down) = f_surface
                end if

                !headboard catchment
            else
                dx = 0.0
                k_musk = 0.0
                x_musk = 0.0

                q = r
                hydraulics%outgoing_q_current(i_catch) = q
                hydraulics%outgoing_groundwater_fraction_current(i_catch) = r_groundwater/q
                hydraulics%outgoing_subsurface_fraction_current(i_catch) = r_subsurface/q
                hydraulics%outgoing_surface_fraction_current(i_catch) = r_surface/q

                ! Flows routing in each catchment are used as upstream boundary in downstream
                ! catchment
                i_down = basin%downstream_catchment(i_catch)

                if (i_down > 0) then

                    q_down = hydraulics%incoming_q_current(i_down)
                    q_groundwater = hydraulics%incoming_groundwater_fraction_current(i_down)*q_down
                    !underground flow
                    q_subsurface = hydraulics%incoming_subsurface_fraction_current(i_down)*q_down
                    !subsurface flow
                    q_surface = hydraulics%incoming_surface_fraction_current(i_down)*q_down
                    !runoff

                    q_down = q_down + r
                    hydraulics%incoming_q_current(i_down) = q_down

                    !MUSKINGUM-CUNGE boundary condition
                    do i_step = 1, n_route_steps + 1
                        q_prev = hydraulics%outgoing_q_previous(i_catch)
                        q_boundary_change = (i_step - 1)*(q - q_prev)/n_route_steps
                        hydraulics%incoming_q_boundary(i_down, i_step) = hydraulics%incoming_q_boundary(i_down, i_step) + q_prev &
                            & + q_boundary_change
                    end do

                    !update proportions
                    hydraulics%incoming_groundwater_fraction_current(i_down) = (q_groundwater + r_groundwater)/q_down
                    hydraulics%incoming_subsurface_fraction_current(i_down) = (q_subsurface + r_subsurface)/q_down
                    hydraulics%incoming_surface_fraction_current(i_down) = (q_surface + r_surface)/q_down
                end if
            end if

            !STORE OUTPUT INFORMATION
            hydraulics%inertial_q(i_catch) = q
            !Saves in inertial_q #v1.41
            flow_diagnostics%incremental_q(i_catch) = r
            flow_diagnostics%groundwater_q(i_catch) = r_groundwater

            !Iteration to find river velocity by inversion of manning eq.
            h_prev = 3.0
            do
                depth_discharge_term = (q*roughness/slope**0.5)**0.6
                depth_geometry_term = (b_river + 2*h_prev)**0.4
                h_curr = depth_discharge_term*depth_geometry_term/b_river
                if (abs(h_curr - h_prev) < 0.005) exit
                h_prev = h_curr
            end do

            hydraulics%flow_velocity(i_catch) = q/(h_curr*b_river)

        end do
        return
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
        & c_down_prev)

        use river_types, only: &
            & land_river_exchange, &
            & river_state
        use configuration_types, only: &
            & max_muskingum_reach_count

        implicit none

        type(land_river_exchange), intent(in) :: exchange
        type(river_state), intent(inout) :: hydraulics

        ! Symbols:
        ! i_catch    catchment index [1]
        ! n_reach    routing-reach count [1]
        ! n_step     routing-substep count [1]
        ! q_in       upstream river discharge [m3/s]
        ! q_out      downstream routed river discharge [m3/s]
        ! c_up_prev  previous upstream-flow coefficient [1]
        ! c_up_curr  current upstream-flow coefficient [1]
        ! c_down_prev previous downstream-flow coefficient [1]
        ! q          reach river-discharge array [m3/s]
        ! q_loss     prescribed upstream loss [m3/s]
        ! q_next     routed river discharge at the next reach and timestep [m3/s]
        integer(int32), intent(in) :: i_catch
        integer(int32), intent(in) :: n_reach
        integer(int32), intent(in) :: n_step
        real(real64), intent(in) :: q_in
        real(real64), intent(in) :: c_up_prev
        real(real64), intent(in) :: c_up_curr
        real(real64), intent(in) :: c_down_prev
        real(real64), intent(out) :: q_out
        integer(int32) :: i_step
        integer(int32) :: i_reach

        real(real64), allocatable :: q(:, :)
        real(real64) :: q_loss
        real(real64) :: q_next
        allocate (q(n_reach + 1, n_step + 1))

        if (n_reach > max_muskingum_reach_count) stop &
            & 'MUITOS SUBTRECHOS NA ROTINA MUSK'

        q = 0.0
        hydraulics%outgoing_q_boundary(i_catch, 1) = q_in

        q_loss = 0.0

        !Upstream boundary conditions
        do i_step = 1, n_step + 1
            ! Remove open-water evaporation and prescribed losses at the upstream boundary.
            q(1, i_step) = max(hydraulics%incoming_q_boundary(i_catch, i_step) - exchange%open_water_evaporation_q(i_catch) - &
                & q_loss, 0.0)
        end do

        !Initial conditions
        do i_reach = 1, n_reach + 1
            q(i_reach, 1) = hydraulics%initial_river_q(i_catch, i_reach)
        end do

        do i_step = 1, n_step
            do i_reach = 1, n_reach
                q_next = c_up_prev*q(i_reach, i_step) + c_up_curr*q(i_reach, i_step + 1) + c_down_prev*q(i_reach + 1, i_step)
                q(i_reach + 1, i_step + 1) = q_next
                !Avoid negative flows
                q(i_reach + 1, i_step + 1) = max(q(i_reach + 1, i_step + 1), 0.0)
            end do
            !Save output flows (all stretches and times)
            hydraulics%outgoing_q_boundary(i_catch, i_step + 1) = q(n_reach + 1, i_step + 1)
        end do

        !Save Initial Condition values to next Muskingum-Cunge simulation
        hydraulics%initial_river_q(i_catch, 1) = hydraulics%incoming_q_boundary(i_catch, n_step + 1)
        do i_reach = 2, n_reach + 1
            hydraulics%initial_river_q(i_catch, i_reach) = q(i_reach, n_step + 1)
        end do

        ! Save last downstream value. This value is returned to route_muskingum_cunge_network
        ! SUBROUTINE.
        q_out = q(n_reach + 1, n_step + 1)

        deallocate (q)
        return
    end subroutine route_muskingum_cunge

end module river_muskingum_cunge
