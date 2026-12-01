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

        integer(int32) :: i_catch    ! catchment index [1]
        integer(int32) :: i_down     ! downstream-catchment index [1]
        integer(int32) :: i_subst    ! substitution index [1]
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
            & n_musk => river_coefficients%muskingum_reach_count, &    ! muskingum reach count [1]
            & n_subst => boundaries%substitution_count, &    ! substitution count [1]
            & subst_catch => boundaries%substitution_catchment, &
            & q_subst => boundaries%substituted_q)           ! substituted discharge [m3/s]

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
                if (n_musk(i_catch) .gt. 0) then
                    q = q_in(i_catch) + r
                    q_in(i_catch) = q
                    q_out(i_catch) = q
                    i_down = downstream(i_catch)
                    if (i_down > 0) q_in(i_down) = q_in(i_down) + q
                else
                    q = r
                    q_out(i_catch) = q
                    q_in(i_catch) = q
                    i_down = downstream(i_catch)
                    if (i_down > 0) q_in(i_down) = q_in(i_down) + q
                end if
                do i_subst = 1, n_subst
                    if (i_catch == subst_catch(i_subst)) then
                        q_in(i_down) = q_subst(i_subst, 1)
                        exit
                    end if
                end do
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
            & routing_options, &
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
        !This Sub-Routine calculates the flow routing in drainage network .

        use configuration_types, only: &
            & run_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & routing_options, &
            & river_parameters, &
            & river_boundaries, &
            & land_river_exchange, &
            & river_state
        use diagnostics_types, only: &
            & river_diagnostics

        implicit none

        type(routing_options), intent(in) :: routing_settings
        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(in) :: river_coefficients
        type(river_boundaries), intent(in) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(river_diagnostics), intent(inout) :: flow_diagnostics

        integer(int32), intent(in) :: i_model_step    ! current model timestep index [1]

        integer(int32) :: i_catch                     ! catchment index [1]
        integer(int32) :: i_sub                       ! subbasin index [1]
        real(real64) :: dx                            ! routing-reach length [m]
        !Space-step
        real(real64) :: x_musk                        ! Muskingum weighting factor [1]
        real(real64) :: k_musk                        ! Muskingum travel-time parameter [s]
        real(real64) :: q_ref                         ! reference river discharge [m3/s]
        real(real64) :: b_river                       ! river width [m]
        real(real64) :: slope                         ! river slope [1]
        real(real64) :: celerity                      ! wave celerity [m/s]
        real(real64) :: roughness                     ! Manning roughness coefficient [s/m**(1/3)]
        real(real64) :: depth_discharge_term          ! discharge term in the Manning inversion [m**(8/5)]
        real(real64) :: depth_geometry_term           ! geometry term in the Manning inversion [m**(2/5)]
        ! Muskingum-Cunge reach parameters.
        real(real64) :: r                             ! catchment runoff entering the river [m3/s]
        real(real64) :: r_groundwater                 ! groundwater-runoff discharge [m3/s]
        real(real64) :: r_subsurface                  ! subsurface-runoff discharge [m3/s]
        real(real64) :: r_surface                     ! surface-runoff discharge [m3/s]
        real(real64) :: q                             ! routed river discharge [m3/s]
        real(real64) :: q_prev                        ! previous routed river discharge [m3/s]
        real(real64) :: q_down                        ! routed discharge entering the downstream catchment [m3/s]
        real(real64) :: q_boundary                    ! interpolated routing-boundary discharge [m3/s]
        real(real64) :: q_boundary_change             ! interpolated change in routing-boundary discharge [m3/s]
        real(real64) :: q_groundwater                 ! groundwater component of incoming river discharge [m3/s]
        real(real64) :: q_subsurface                  ! subsurface component of incoming river discharge [m3/s]
        real(real64) :: q_surface                     ! surface component of incoming river discharge [m3/s]
        real(real64) :: r_prev                        ! previous catchment runoff entering the river [m3/s]
        real(real64) :: f_groundwater                 ! groundwater fraction of routed discharge [1]
        real(real64) :: f_subsurface                  ! subsurface fraction of routed discharge [1]
        real(real64) :: f_surface                     ! surface fraction of routed discharge [1]
        real(real64) :: v_groundwater                 ! groundwater routing volume [m3]
        real(real64) :: v_subsurface                  ! subsurface routing volume [m3]
        real(real64) :: v_surface                     ! surface routing volume [m3]
        real(real64) :: dt_route                      ! routing-substep duration [s]
        real(real64) :: c_denom                       ! coefficient denominator [s]
        real(real64) :: v_route                       ! total routed component volume [m3]
        integer(int32) :: i_down                      ! downstream catchment index [1]
        !Auxiliary variables
        integer(int32) :: n_reach                     ! routing-reach count [1]
        integer(int32) :: n_step                      ! routing-substep count [1]
        real(real64) :: c_up_prev                     ! previous upstream-flow coefficient [1]
        real(real64) :: c_up_curr                     ! current upstream-flow coefficient [1]
        real(real64) :: c_down_prev                   ! previous downstream-flow coefficient [1]
        !Muskingum-Cunge coefficients

        real(real64) :: h_prev                        ! previous trial flow depth [m]
        real(real64) :: h_curr                        ! current trial flow depth [m]
        !To compute velocities

        !Counters
        integer(int32) :: n_route_steps               ! model-step routing-substep count [1]
        integer(int32) :: i_step                      ! routing-substep index [1]
        integer(int32) :: i_search                    ! substitution-search index [1]
        integer(int32) :: i_subst                     ! substitution index [1]

        associate ( &
            & dt_musk => river_coefficients%muskingum_timestep, &      ! muskingum timestep [s]
            & river_method => river_coefficients%routing_method, &
            & n_musk => river_coefficients%muskingum_reach_count, &    ! muskingum reach count [1]
            & c_wave => river_coefficients%wave_celerity, &            ! wave celerity [m/s]
            & q_ref_all => river_coefficients%reference_q, &           ! reference discharge [m3/s]
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & sub_of_catch => basin%catchment_subbasin, &
            & downstream => basin%downstream_catchment, &
            & dt_model => settings%model_timestep, &    ! model timestep [s]
            & sub_first => settings%first_subbasin, &
            & sub_last => settings%last_subbasin, &
            & q_in_prev => hydraulics%incoming_q_previous, &                            ! incoming discharge previous [m3/s]
            & q_in => hydraulics%incoming_q_current, &                                  ! incoming discharge current [m3/s]
            & q_out_prev => hydraulics%outgoing_q_previous, &                           ! outgoing discharge previous [m3/s]
            & q_out => hydraulics%outgoing_q_current, &                                 ! outgoing discharge current [m3/s]
            & f_bas_in_prev => hydraulics%incoming_groundwater_fraction_previous, &     ! incoming groundwater fraction previous [1]
            & f_bas_in => hydraulics%incoming_groundwater_fraction_current, &           ! incoming groundwater fraction current [1]
            & f_int_in_prev => hydraulics%incoming_subsurface_fraction_previous, &      ! incoming subsurface fraction previous [1]
            & f_int_in => hydraulics%incoming_subsurface_fraction_current, &            ! incoming subsurface fraction current [1]
            & f_sup_in_prev => hydraulics%incoming_surface_fraction_previous, &         ! incoming surface fraction previous [1]
            & f_sup_in => hydraulics%incoming_surface_fraction_current, &               ! incoming surface fraction current [1]
            & f_bas_out_prev => hydraulics%outgoing_groundwater_fraction_previous, &    ! outgoing groundwater fraction previous [1]
            & f_bas_out => hydraulics%outgoing_groundwater_fraction_current, &          ! outgoing groundwater fraction current [1]
            & f_int_out_prev => hydraulics%outgoing_subsurface_fraction_previous, &     ! outgoing subsurface fraction previous [1]
            & f_int_out => hydraulics%outgoing_subsurface_fraction_current, &           ! outgoing subsurface fraction current [1]
            & f_sup_out_prev => hydraulics%outgoing_surface_fraction_previous, &        ! outgoing surface fraction previous [1]
            & f_sup_out => hydraulics%outgoing_surface_fraction_current, &              ! outgoing surface fraction current [1]
            & q_up_bc => hydraulics%incoming_q_boundary, &                              ! incoming discharge boundary [m3/s]
            & q_down_bc => hydraulics%outgoing_q_boundary, &                            ! outgoing discharge boundary [m3/s]
            & v_bas_route => hydraulics%groundwater_routing_volume, &                   ! groundwater routing volume [m3]
            & v_int_route => hydraulics%subsurface_routing_volume, &                    ! subsurface routing volume [m3]
            & v_sup_route => hydraulics%surface_routing_volume, &                       ! surface routing volume [m3]
            & q_river => hydraulics%inertial_q, &                                       ! inertial discharge [m3/s]
            & u_river => hydraulics%flow_velocity, &                                    ! flow velocity [m/s]
            & q_lat_prev => exchange%catchment_q_previous, &    ! catchment discharge previous [m3/s]
            & q_lat => exchange%catchment_q_current, &          ! catchment discharge current [m3/s]
            & q_bas => exchange%groundwater_q, &                ! groundwater discharge [m3/s]
            & q_int => exchange%subsurface_q, &                 ! subsurface discharge [m3/s]
            & q_sup => exchange%surface_q, &                    ! surface discharge [m3/s]
            & use_subst => boundaries%substitution_enabled, &
            & n_subst => boundaries%substitution_count, &    ! substitution count [1]
            & subst_catch => boundaries%substitution_catchment, &
            & q_subst => boundaries%substituted_q, &         ! substituted discharge [m3/s]
            & b_chan => channels%river_width, &     ! river width [m]
            & s_chan => channels%river_slope, &
            & n_chan => channels%n_manning, &       ! Manning roughness [s/m^(1/3)]
            & l_chan => channels%river_length, &    ! river length [km]
            & q_local => flow_diagnostics%incremental_q, &    ! incremental discharge [m3/s]
            & q_bas_all => flow_diagnostics%groundwater_q)    ! groundwater discharge [m3/s]

            if (dt_musk(n_catch) < 0.00001) stop &
                & 'Something wrong in time-step on rede.f90'
            n_route_steps = routing_settings%muskingum_substep_count

            !Initial conditions: initialize_model_state.f90

            ! Advance the previous/current routing state for this model step.
            do i_catch = 1, n_catch
                q_in_prev(i_catch) = q_in(i_catch)
                q_out_prev(i_catch) = q_out(i_catch)
                q_in(i_catch) = 0.0
                q_out(i_catch) = 0.0
                f_bas_in_prev(i_catch) = f_bas_in(i_catch)
                f_int_in_prev(i_catch) = f_int_in(i_catch)
                f_sup_in_prev(i_catch) = f_sup_in(i_catch)
                f_bas_out_prev(i_catch) = f_bas_out(i_catch)
                f_int_out_prev(i_catch) = f_int_out(i_catch)
                f_sup_out_prev(i_catch) = f_sup_out(i_catch)
                q_lat_prev(i_catch) = q_lat(i_catch)
            end do
            q_up_bc = 0.0
            q_down_bc = 0.0

            do i_catch = 1, n_catch

                if (use_subst(i_catch) == 1) cycle
                ! RP:  Does not compute upstream catchments of replacement catchments

                i_sub = sub_of_catch(i_catch)

                !code used to calibraton
                if ((i_sub < sub_first) .or. (i_sub > sub_last)) cycle
                ! Manual controls for specialized calibration

                r_groundwater = q_bas(i_catch)
                r_subsurface = q_int(i_catch)
                r_surface = q_sup(i_catch)
                r = r_groundwater + r_subsurface + r_surface
                r_prev = q_lat_prev(i_catch)
                b_river = b_chan(i_catch)
                slope = s_chan(i_catch)
                roughness = n_chan(i_catch)
                q_lat(i_catch) = r
                !Total of flow in each catchment

                ! Flag used to HD model:
                if (river_method(i_catch) == 1) cycle

                !Catchment with river
                if (n_musk(i_catch) .gt. 0) then

                    dt_route = dt_musk(i_catch)
                    dx = l_chan(i_catch)*1000./n_musk(i_catch)
                    k_musk = dx/c_wave(i_catch)
                    q_ref = q_ref_all(i_catch)
                    celerity = c_wave(i_catch)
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
                    q = q_in(i_catch)
                    q_groundwater = f_bas_in(i_catch)*q
                    !underground flow
                    q_subsurface = f_int_in(i_catch)*q
                    !subsurface flow
                    q_surface = f_sup_in(i_catch)*q
                    !runoff

                    q = q + r
                    q_in(i_catch) = q

                    !MUSKINGUM-CUNGE Boundary conditions
                    do i_step = 1, n_route_steps + 1
                        q_boundary_change = (i_step - 1)*(r - r_prev)/n_route_steps
                        q_up_bc(i_catch, i_step) = q_up_bc(i_catch, i_step) + r_prev + q_boundary_change
                    end do

                    !Update proportions
                    f_groundwater = (q_groundwater + r_groundwater)/q
                    f_subsurface = (q_subsurface + r_subsurface)/q
                    f_surface = (q_surface + r_surface)/q
                    f_bas_in(i_catch) = f_groundwater
                    f_int_in(i_catch) = f_subsurface
                    f_sup_in(i_catch) = f_surface

                    !Update volume proportions
                    v_groundwater = v_bas_route(i_catch) + f_groundwater*q*dt_model
                    v_subsurface = v_int_route(i_catch) + f_subsurface*q*dt_model
                    v_surface = v_sup_route(i_catch) + f_surface*q*dt_model

                    q_prev = q_out_prev(i_catch)
                    n_reach = n_musk(i_catch)
                    n_step = routing_settings%muskingum_substep_count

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
                    q_out(i_catch) = q

                    !Update volume proportions
                    v_route = v_groundwater + v_subsurface + v_surface
                    f_groundwater = v_groundwater/v_route
                    f_subsurface = v_subsurface/v_route
                    f_surface = v_surface/v_route
                    f_bas_out(i_catch) = f_groundwater
                    f_int_out(i_catch) = f_subsurface
                    f_sup_out(i_catch) = f_surface
                    v_bas_route(i_catch) = max(0.0, v_groundwater - f_groundwater*q*dt_model)
                    v_int_route(i_catch) = max(0.0, v_subsurface - f_subsurface*q*dt_model)
                    v_sup_route(i_catch) = max(0.0, v_surface - f_surface*q*dt_model)

                    ! Flows routing in each catchment are used as upstream boundary in downstream
                    ! catchment
                    i_down = downstream(i_catch)

                    if (i_down > 0) then

                        q_down = q_in(i_down)
                        q_groundwater = f_bas_in(i_down)*q_down
                        !underground flow
                        q_subsurface = f_int_in(i_down)*q_down
                        !subsurface flow
                        q_surface = f_sup_in(i_down)*q_down
                        !runoff

                        q_down = q_down + q
                        q_in(i_down) = q_down

                        !Muskingum-Cunge boundary condition
                        !Tests if calculated flow must be replaced by flow by file
                        i_subst = 0
                        do i_search = 1, n_subst
                            if (i_model_step > 1 .and. i_catch == subst_catch(i_search)) then
                                i_subst = i_search
                                exit
                            else
                                i_subst = 0
                            end if
                        end do

                        if (i_subst > 0) then
                            if (q_subst(i_subst, i_model_step) < 0.0) then
                                !Problem in read data
                                !Uses calculated flow
                                do i_step = 1, n_route_steps + 1
                                    q_boundary = q_down_bc(i_catch, i_step)
                                    q_up_bc(i_down, i_step) = q_up_bc(i_down, i_step) + q_boundary
                                    !update boundary
                                end do
                            else
                                !use flow from file
                                q_in(i_down) = q_subst(i_subst, i_model_step)
                                q_down = q_in(i_down)
                                do i_step = 1, n_route_steps + 1
                                    !Replaces calculated flow by read flow (from file)
                                    q_prev = q_subst(i_subst, i_model_step - 1)
                                    q_boundary = q_subst(i_subst, i_model_step)
                                    q_up_bc(i_down, i_step) = q_prev + (i_step - 1)*(q_boundary - q_prev)/n_route_steps
                                end do
                            end if
                        else
                            do i_step = 1, n_route_steps + 1
                                q_boundary = q_down_bc(i_catch, i_step)
                                q_up_bc(i_down, i_step) = q_up_bc(i_down, i_step) + q_boundary
                                !Update boundary
                            end do
                        end if

                        !Update proportions
                        f_groundwater = (q_groundwater + f_bas_out(i_catch)*q)/q_down
                        f_subsurface = (q_subsurface + f_int_out(i_catch)*q)/q_down
                        f_surface = (q_surface + f_sup_out(i_catch)*q)/q_down
                        f_bas_in(i_down) = f_groundwater
                        f_int_in(i_down) = f_subsurface
                        f_sup_in(i_down) = f_surface
                    end if

                    !headboard catchment
                else
                    dx = 0.0
                    k_musk = 0.0
                    x_musk = 0.0

                    q = r
                    q_out(i_catch) = q
                    f_bas_out(i_catch) = r_groundwater/q
                    f_int_out(i_catch) = r_subsurface/q
                    f_sup_out(i_catch) = r_surface/q

                    ! Flows routing in each catchment are used as upstream boundary in downstream
                    ! catchment
                    i_down = downstream(i_catch)

                    if (i_down > 0) then

                        q_down = q_in(i_down)
                        q_groundwater = f_bas_in(i_down)*q_down
                        !underground flow
                        q_subsurface = f_int_in(i_down)*q_down
                        !subsurface flow
                        q_surface = f_sup_in(i_down)*q_down
                        !runoff

                        q_down = q_down + r
                        q_in(i_down) = q_down

                        !MUSKINGUM-CUNGE boundary condition
                        do i_step = 1, n_route_steps + 1
                            q_prev = q_out_prev(i_catch)
                            q_boundary_change = (i_step - 1)*(q - q_prev)/n_route_steps
                            q_up_bc(i_down, i_step) = q_up_bc(i_down, i_step) + q_prev + q_boundary_change
                        end do

                        !update proportions
                        f_bas_in(i_down) = (q_groundwater + r_groundwater)/q_down
                        f_int_in(i_down) = (q_subsurface + r_subsurface)/q_down
                        f_sup_in(i_down) = (q_surface + r_surface)/q_down
                    end if
                end if

                !STORE OUTPUT INFORMATION
                q_river(i_catch) = q
                !Saves in inertial_q #v1.41
                q_local(i_catch) = r
                q_bas_all(i_catch) = r_groundwater

                !Iteration to find river velocity by inversion of manning eq.
                h_prev = 3.0
                do
                    depth_discharge_term = (q*roughness/slope**0.5)**0.6
                    depth_geometry_term = (b_river + 2*h_prev)**0.4
                    h_curr = depth_discharge_term*depth_geometry_term/b_river
                    if (abs(h_curr - h_prev) < 0.005) exit
                    h_prev = h_curr
                end do

                u_river(i_catch) = q/(h_curr*b_river)

            end do
        end associate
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

        integer(int32), intent(in) :: i_catch      ! catchment index [1]
        integer(int32), intent(in) :: n_reach      ! routing-reach count [1]
        integer(int32), intent(in) :: n_step       ! routing-substep count [1]
        real(real64), intent(in) :: q_in           ! upstream river discharge [m3/s]
        real(real64), intent(in) :: c_up_prev      ! previous upstream-flow coefficient [1]
        real(real64), intent(in) :: c_up_curr      ! current upstream-flow coefficient [1]
        real(real64), intent(in) :: c_down_prev    ! previous downstream-flow coefficient [1]
        real(real64), intent(out) :: q_out         ! downstream routed river discharge [m3/s]
        integer(int32) :: i_step
        integer(int32) :: i_reach

        real(real64), allocatable :: q(:, :)       ! reach river-discharge array [m3/s]
        real(real64) :: q_loss                     ! prescribed upstream loss [m3/s]
        real(real64) :: q_next                     ! routed river discharge at the next reach and timestep [m3/s]
        associate ( &
            & q_down_bc => hydraulics%outgoing_q_boundary, &    ! outgoing discharge boundary [m3/s]
            & q_up_bc => hydraulics%incoming_q_boundary, &      ! incoming discharge boundary [m3/s]
            & q_init => hydraulics%initial_river_q, &           ! initial river discharge [m3/s]
            & q_evap => exchange%open_water_evaporation_q)    ! open water evaporation discharge [m3/s]

            allocate (q(n_reach + 1, n_step + 1))

            if (n_reach > max_muskingum_reach_count) stop &
                & 'MUITOS SUBTRECHOS NA ROTINA MUSK'

            q = 0.0
            q_down_bc(i_catch, 1) = q_in

            q_loss = 0.0

            !Upstream boundary conditions
            do i_step = 1, n_step + 1
                ! Remove open-water evaporation and prescribed losses at the upstream boundary.
                q(1, i_step) = max(q_up_bc(i_catch, i_step) - q_evap(i_catch) - q_loss, 0.0)
            end do

            !Initial conditions
            do i_reach = 1, n_reach + 1
                q(i_reach, 1) = q_init(i_catch, i_reach)
            end do

            do i_step = 1, n_step
                do i_reach = 1, n_reach
                    q_next = c_up_prev*q(i_reach, i_step) + c_up_curr*q(i_reach, i_step + 1) + c_down_prev*q(i_reach + 1, i_step)
                    q(i_reach + 1, i_step + 1) = q_next
                    !Avoid negative flows
                    q(i_reach + 1, i_step + 1) = max(q(i_reach + 1, i_step + 1), 0.0)
                end do
                !Save output flows (all stretches and times)
                q_down_bc(i_catch, i_step + 1) = q(n_reach + 1, i_step + 1)
            end do

            !Save Initial Condition values to next Muskingum-Cunge simulation
            q_init(i_catch, 1) = q_up_bc(i_catch, n_step + 1)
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
