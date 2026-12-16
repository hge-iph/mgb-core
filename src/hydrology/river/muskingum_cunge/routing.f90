module river_muskingum

    use, intrinsic :: iso_fortran_env, only: int32, real64
    use river_assimilation, only: discharge_correction_volume
    implicit none
    private
    public :: calculate_muskingum_cunge_parameters, initialize_muskingum_cunge_routing, &
        & route_muskingum_cunge_network

    public :: validate_muskingum_assimilation

contains
    subroutine validate_muskingum_assimilation
        use config, only: &
            & assimilation_enabled, &
            & routing_method
        use forcing, only: &
            & assimilation_catchment, &
            & assimilation_series_id
        integer :: index
        if (assimilation_enabled /= 1) return
        do index = 1, size(assimilation_series_id)
            if (routing_method(assimilation_catchment(index)) /= 0) cycle
            call validate_mc_observation( &
                & index)
        end do
    end subroutine validate_muskingum_assimilation
    subroutine validate_mc_observation( &
        & index)
        use config, only: &
            & boundary_discharge
        use forcing, only: &
            & assimilation_condition, &
            & assimilation_series_count, &
            & assimilation_series_index, &
            & assimilation_series_offset, &
            & assimilation_series_value
        integer, intent(in) :: index
        integer :: first
        integer :: last
        integer :: series_index
        if (assimilation_condition(index) /= boundary_discharge) error stop 'Muskingum-Cunge supports discharge observations only'
        series_index = assimilation_series_index(index)
        first = assimilation_series_offset(series_index)
        last = first + assimilation_series_count(series_index) - 1
        if (any(assimilation_series_value(first:last) < 0)) &
            & error stop 'Muskingum-Cunge observed discharge must be nonnegative'
    end subroutine validate_mc_observation
    subroutine initialize_muskingum_cunge_routing
        use attributes, only: &
            & downstream_catchment
        use config, only: &
            & catchment_count
        use parameters, only: &
            & muskingum_reach_count
        use state, only: &
            & catchment_q_current, &
            & catchment_q_previous, &
            & groundwater_q, &
            & incoming_groundwater_fraction_current, &
            & incoming_q_boundary, &
            & incoming_q_current, &
            & incoming_q_previous, &
            & incoming_subsurface_fraction_current, &
            & incoming_surface_fraction_current, &
            & initial_river_q, &
            & outgoing_q_boundary, &
            & outgoing_q_current, &
            & outgoing_q_previous, &
            & subsurface_q, &
            & surface_q

        implicit none

        ! Symbols:
        ! i_catch catchment index [1]
        ! i_down  downstream-catchment index [1]
        ! r       catchment runoff entering the river [m3/s]
        ! q       routed river discharge [m3/s]
        integer(int32) :: i_catch
        integer(int32) :: i_down
        real(real64) :: r
        real(real64) :: q

        incoming_q_current = 0.0
        incoming_groundwater_fraction_current = 0.0
        incoming_subsurface_fraction_current = 0.0
        incoming_surface_fraction_current = 0.0
        incoming_q_previous = 0.0
        outgoing_q_previous = 0.0
        outgoing_q_current = 0.0
        catchment_q_previous = 0.0
        catchment_q_current = 0.0
        initial_river_q = 0.0
        incoming_q_boundary = 0.0
        outgoing_q_boundary = 0.0

        do i_catch = 1, catchment_count
            r = groundwater_q(i_catch) + subsurface_q(i_catch) + surface_q(i_catch)
            catchment_q_current(i_catch) = r
            catchment_q_previous(i_catch) = r
            if (muskingum_reach_count(i_catch) .gt. 0) then
                q = incoming_q_current(i_catch) + r
                incoming_q_current(i_catch) = q
                outgoing_q_current(i_catch) = q
                i_down = downstream_catchment(i_catch)
                if (i_down > 0) incoming_q_current(i_down) = incoming_q_current(i_down) + q
            else
                q = r
                outgoing_q_current(i_catch) = q
                incoming_q_current(i_catch) = q
                i_down = downstream_catchment(i_catch)
                if (i_down > 0) incoming_q_current(i_down) = incoming_q_current(i_down) + q
            end if
        end do
        outgoing_q_previous = outgoing_q_current
        incoming_q_previous = incoming_q_current
        do i_catch = 1, catchment_count
            initial_river_q(i_catch, :) = incoming_q_current(i_catch)
            incoming_q_boundary(i_catch, :) = incoming_q_current(i_catch)
            outgoing_q_boundary(i_catch, :) = outgoing_q_current(i_catch)
        end do
    end subroutine initialize_muskingum_cunge_routing
    subroutine calculate_muskingum_cunge_parameters
        use attributes, only: &
            & catchment_order, &
            & n_manning, &
            & river_length, &
            & river_slope, &
            & river_width
        use config, only: &
            & catchment_count, &
            & max_muskingum_reach_count, &
            & model_timestep, &
            & muskingum_substep_count
        use parameters, only: &
            & muskingum_reach_count, &
            & muskingum_timestep, &
            & reference_q, &
            & wave_celerity

        implicit none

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
        real(real64) :: dispersion_term    ! Fread reach-length dispersion factor [1]
        real(real64) :: q_ref
        real(real64) :: b_river
        real(real64) :: slope
        real(real64) :: l_total
        real(real64) :: celerity
        real(real64) :: roughness

        do i_catch = 1, catchment_count
            if (catchment_order(i_catch) > 1) then
                q_ref = reference_q(i_catch)
                slope = river_slope(i_catch)
                b_river = river_width(i_catch)
                roughness = n_manning(i_catch)
                l_total = river_length(i_catch)*1000.
                dt_model = model_timestep
                n_step = muskingum_substep_count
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
                muskingum_timestep(i_catch) = dt_route
                muskingum_reach_count(i_catch) = n_reach
                wave_celerity(i_catch) = celerity

            else
                muskingum_timestep(i_catch) = 0.0
                muskingum_reach_count(i_catch) = 0
            end if

        end do
    end subroutine calculate_muskingum_cunge_parameters
    subroutine route_muskingum_cunge_network( &
        & i_model_step)
        use attributes, only: &
            & catchment_subbasin, &
            & downstream_catchment, &
            & n_manning, &
            & river_length, &
            & river_slope, &
            & river_width
        use config, only: &
            & assimilation_enabled, &
            & catchment_count, &
            & first_subbasin, &
            & last_subbasin, &
            & model_timestep, &
            & muskingum_substep_count, &
            & routing_method
        use forcing, only: &
            & assimilation_index_by_catchment
        use parameters, only: &
            & muskingum_reach_count, &
            & muskingum_timestep, &
            & reference_q, &
            & wave_celerity
        use state, only: &
            & catchment_q_current, &
            & catchment_q_previous, &
            & flow_velocity, &
            & groundwater_q, &
            & groundwater_q_output, &
            & groundwater_routing_volume, &
            & incoming_groundwater_fraction_current, &
            & incoming_groundwater_fraction_previous, &
            & incoming_q_boundary, &
            & incoming_q_current, &
            & incoming_q_previous, &
            & incoming_subsurface_fraction_current, &
            & incoming_subsurface_fraction_previous, &
            & incoming_surface_fraction_current, &
            & incoming_surface_fraction_previous, &
            & incremental_q_output, &
            & inertial_q, &
            & open_water_evaporation_q, &
            & outgoing_groundwater_fraction_current, &
            & outgoing_groundwater_fraction_previous, &
            & outgoing_q_boundary, &
            & outgoing_q_current, &
            & outgoing_q_previous, &
            & outgoing_subsurface_fraction_current, &
            & outgoing_subsurface_fraction_previous, &
            & outgoing_surface_fraction_current, &
            & outgoing_surface_fraction_previous, &
            & subsurface_q, &
            & subsurface_routing_volume, &
            & surface_q, &
            & surface_routing_volume

        implicit none

        ! Symbols:
        ! i_model_step    current model timestep index [1]
        ! i_catch      catchment index [1]
        ! i_sub        subbasin index [1]
        ! i_down       downstream-catchment index [1]
        ! i_step       routing-substep index [1]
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
        integer(int32), intent(in) :: i_model_step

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
        integer :: site
        logical :: forced_inflow(catchment_count + 1)
        real(real64) :: left_adjust(catchment_count + 1, muskingum_substep_count)
        real(real64) :: forced_left(muskingum_substep_count)
        real(real64) :: outer_start
        real(real64) :: segment_duration
        real(real64) :: left
        real(real64) :: right
        real(real64) :: correction
        real(real64) :: available_q
        real(real64) :: local_input_volume
        real(real64) :: routed_volume
        integer(int32) :: n_route_steps
        integer(int32) :: i_step

        n_route_steps = muskingum_substep_count

        !Initial conditions: initialize_model_state.f90

        ! Advance the previous/current routing state for this model step.
        do i_catch = 1, catchment_count
            incoming_q_previous(i_catch) = incoming_q_current(i_catch)
            outgoing_q_previous(i_catch) = outgoing_q_current(i_catch)
            incoming_q_current(i_catch) = 0.0
            outgoing_q_current(i_catch) = 0.0
            incoming_groundwater_fraction_previous(i_catch) = incoming_groundwater_fraction_current(i_catch)
            incoming_subsurface_fraction_previous(i_catch) = incoming_subsurface_fraction_current(i_catch)
            incoming_surface_fraction_previous(i_catch) = incoming_surface_fraction_current(i_catch)
            outgoing_groundwater_fraction_previous(i_catch) = outgoing_groundwater_fraction_current(i_catch)
            outgoing_subsurface_fraction_previous(i_catch) = outgoing_subsurface_fraction_current(i_catch)
            outgoing_surface_fraction_previous(i_catch) = outgoing_surface_fraction_current(i_catch)
            catchment_q_previous(i_catch) = catchment_q_current(i_catch)
        end do
        incoming_q_boundary = 0.0
        outgoing_q_boundary = 0.0
        forced_inflow = .false.
        left_adjust = 0
        outer_start = real(i_model_step - 1, real64)*real(model_timestep, real64)
        segment_duration = real(model_timestep, real64)/n_route_steps
        do i_catch = 1, catchment_count

            i_sub = catchment_subbasin(i_catch)

            !code used to calibraton
            if ((i_sub < first_subbasin) .or. (i_sub > last_subbasin)) cycle
            ! Manual controls for specialized calibration

            r_groundwater = groundwater_q(i_catch)
            r_subsurface = subsurface_q(i_catch)
            r_surface = surface_q(i_catch)
            r = r_groundwater + r_subsurface + r_surface
            r_prev = catchment_q_previous(i_catch)
            b_river = river_width(i_catch)
            slope = river_slope(i_catch)
            roughness = n_manning(i_catch)
            catchment_q_current(i_catch) = r
            !Total of flow in each catchment

            ! Flag used to HD model:
            if (routing_method(i_catch) == 1) cycle

            site = 0
            if (assimilation_enabled == 1) site = assimilation_index_by_catchment(i_catch)

            !Catchment with river
            if (muskingum_reach_count(i_catch) .gt. 0) then

                dt_route = muskingum_timestep(i_catch)
                if (dt_route <= 0) error stop 'Nonpositive Muskingum-Cunge routing timestep'
                dx = river_length(i_catch)*1000./muskingum_reach_count(i_catch)
                k_musk = dx/wave_celerity(i_catch)
                q_ref = reference_q(i_catch)
                celerity = wave_celerity(i_catch)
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
                q = incoming_q_current(i_catch)
                q_groundwater = incoming_groundwater_fraction_current(i_catch)*q
                !underground flow
                q_subsurface = incoming_subsurface_fraction_current(i_catch)*q
                !subsurface flow
                q_surface = incoming_surface_fraction_current(i_catch)*q
                !runoff

                q = q + r
                incoming_q_current(i_catch) = q

                !MUSKINGUM-CUNGE Boundary conditions
                do i_step = 1, n_route_steps + 1
                    q_boundary_change = (i_step - 1)*(r - r_prev)/n_route_steps
                    incoming_q_boundary(i_catch, i_step) = incoming_q_boundary(i_catch, i_step) + r_prev + q_boundary_change
                end do

                !Update proportions
                if (q > 0) then
                    f_groundwater = (q_groundwater + r_groundwater)/q
                    f_subsurface = (q_subsurface + r_subsurface)/q
                    f_surface = (q_surface + r_surface)/q
                else
                    f_groundwater = 1
                    f_subsurface = 0
                    f_surface = 0
                end if
                incoming_groundwater_fraction_current(i_catch) = f_groundwater
                incoming_subsurface_fraction_current(i_catch) = f_subsurface
                incoming_surface_fraction_current(i_catch) = f_surface

                q_prev = outgoing_q_previous(i_catch)
                n_reach = muskingum_reach_count(i_catch)
                n_step = muskingum_substep_count

                call route_muskingum_cunge( &
                    & i_catch, &
                    & q_prev, &
                    & q, &
                    & n_reach, &
                    & n_step, &
                    & c_up_prev, &
                    & c_up_curr, &
                    & c_down_prev, &
                    & forced_inflow(i_catch), &
                    & left_adjust(i_catch, :), &
                    & site, &
                    & outer_start, &
                    & local_input_volume)
                routed_volume = q*model_timestep
                if (site == 0) then
                    v_groundwater = groundwater_routing_volume(i_catch) + f_groundwater*incoming_q_current(i_catch)*model_timestep
                    v_subsurface = subsurface_routing_volume(i_catch) + f_subsurface*incoming_q_current(i_catch)*model_timestep
                    v_surface = surface_routing_volume(i_catch) + f_surface*incoming_q_current(i_catch)*model_timestep
                else
                    ! Use the same integrated input and output hydrographs as the corrected recurrence.
                    v_groundwater = groundwater_routing_volume(i_catch) + f_groundwater*local_input_volume
                    v_subsurface = subsurface_routing_volume(i_catch) + f_subsurface*local_input_volume
                    v_surface = surface_routing_volume(i_catch) + f_surface*local_input_volume
                    routed_volume = 0.5_real64*segment_duration*sum(outgoing_q_boundary(i_catch, :n_step) &
                        & + outgoing_q_boundary(i_catch, 2:n_step + 1))
                end if
                outgoing_q_current(i_catch) = q

                !Update volume proportions
                v_route = v_groundwater + v_subsurface + v_surface
                if (v_route > 0) then
                    f_groundwater = v_groundwater/v_route
                    f_subsurface = v_subsurface/v_route
                    f_surface = v_surface/v_route
                else
                    f_groundwater = 1
                    f_subsurface = 0
                    f_surface = 0
                end if
                outgoing_groundwater_fraction_current(i_catch) = f_groundwater
                outgoing_subsurface_fraction_current(i_catch) = f_subsurface
                outgoing_surface_fraction_current(i_catch) = f_surface
                groundwater_routing_volume(i_catch) = max(0.0, v_groundwater - f_groundwater*routed_volume)
                subsurface_routing_volume(i_catch) = max(0.0, v_subsurface - f_subsurface*routed_volume)
                surface_routing_volume(i_catch) = max(0.0, v_surface - f_surface*routed_volume)

                ! Flows routing in each catchment are used as upstream boundary in downstream
                ! catchment
                i_down = downstream_catchment(i_catch)

                if (i_down > 0) then

                    q_down = incoming_q_current(i_down)
                    q_groundwater = incoming_groundwater_fraction_current(i_down)*q_down
                    !underground flow
                    q_subsurface = incoming_subsurface_fraction_current(i_down)*q_down
                    !subsurface flow
                    q_surface = incoming_surface_fraction_current(i_down)*q_down
                    !runoff

                    q_down = q_down + q
                    incoming_q_current(i_down) = q_down

                    ! Add the routed hydrograph to the receiving catchment.
                    incoming_q_boundary(i_down, :) = incoming_q_boundary(i_down, :) + outgoing_q_boundary(i_catch, :)
                    !Update proportions
                    if (q_down > 0) then
                        f_groundwater = (q_groundwater + outgoing_groundwater_fraction_current(i_catch)*q)/q_down
                        f_subsurface = (q_subsurface + outgoing_subsurface_fraction_current(i_catch)*q)/q_down
                        f_surface = (q_surface + outgoing_surface_fraction_current(i_catch)*q)/q_down
                    else
                        f_groundwater = 1
                        f_subsurface = 0
                        f_surface = 0
                    end if
                    incoming_groundwater_fraction_current(i_down) = f_groundwater
                    incoming_subsurface_fraction_current(i_down) = f_subsurface
                    incoming_surface_fraction_current(i_down) = f_surface
                end if

                !headboard catchment
            else
                dx = 0.0
                k_musk = 0.0
                x_musk = 0.0

                q = r
                if (site > 0) then
                    ! Direct-routing headwaters pass the corrected lateral inflow through in this substep.
                    q = outgoing_q_previous(i_catch)
                    do i_step = 1, n_route_steps
                        left = r_prev + (i_step - 1)*(r - r_prev)/n_route_steps
                        right = r_prev + i_step*(r - r_prev)/n_route_steps
                        available_q = max(0.0_real64, min(left, right) - open_water_evaporation_q(i_catch))
                        correction = discharge_correction_volume(site, outer_start + (i_step - 1)*segment_duration, &
                            & segment_duration, q, available_q*segment_duration)/segment_duration
                        left = max(0.0_real64, left + correction)
                        if (i_step == 1) outgoing_q_boundary(i_catch, 1) = left
                        forced_left(i_step) = left - outgoing_q_boundary(i_catch, i_step)
                        q = max(0.0_real64, right + correction)
                        outgoing_q_boundary(i_catch, i_step + 1) = q
                    end do
                end if
                outgoing_q_current(i_catch) = q
                if (r > 0) then
                    outgoing_groundwater_fraction_current(i_catch) = r_groundwater/r
                    outgoing_subsurface_fraction_current(i_catch) = r_subsurface/r
                    outgoing_surface_fraction_current(i_catch) = r_surface/r
                else
                    outgoing_groundwater_fraction_current(i_catch) = 1
                    outgoing_subsurface_fraction_current(i_catch) = 0
                    outgoing_surface_fraction_current(i_catch) = 0
                end if

                ! Flows routing in each catchment are used as upstream boundary in downstream
                ! catchment
                i_down = downstream_catchment(i_catch)

                if (i_down > 0) then

                    q_down = incoming_q_current(i_down)
                    q_groundwater = incoming_groundwater_fraction_current(i_down)*q_down
                    !underground flow
                    q_subsurface = incoming_subsurface_fraction_current(i_down)*q_down
                    !subsurface flow
                    q_surface = incoming_surface_fraction_current(i_down)*q_down
                    !runoff

                    q_down = q_down + q
                    incoming_q_current(i_down) = q_down

                    if (site > 0) then
                        incoming_q_boundary(i_down, :) = incoming_q_boundary(i_down, :) + outgoing_q_boundary(i_catch, :)
                        forced_inflow(i_down) = .true.
                        left_adjust(i_down, :) = left_adjust(i_down, :) + forced_left
                    else
                        !MUSKINGUM-CUNGE boundary condition
                        do i_step = 1, n_route_steps + 1
                            q_prev = outgoing_q_previous(i_catch)
                            q_boundary_change = (i_step - 1)*(q - q_prev)/n_route_steps
                            incoming_q_boundary(i_down, i_step) = incoming_q_boundary(i_down, i_step) + q_prev + q_boundary_change
                        end do

                    end if

                    !update proportions
                    if (q_down > 0) then
                        if (site == 0) then
                            incoming_groundwater_fraction_current(i_down) = (q_groundwater + r_groundwater)/q_down
                            incoming_subsurface_fraction_current(i_down) = (q_subsurface + r_subsurface)/q_down
                            incoming_surface_fraction_current(i_down) = (q_surface + r_surface)/q_down
                        else
                            incoming_groundwater_fraction_current(i_down) &
                                & = (q_groundwater + outgoing_groundwater_fraction_current(i_catch)*q)/q_down
                            incoming_subsurface_fraction_current(i_down) &
                                & = (q_subsurface + outgoing_subsurface_fraction_current(i_catch)*q)/q_down
                            incoming_surface_fraction_current(i_down) &
                                & = (q_surface + outgoing_surface_fraction_current(i_catch)*q)/q_down
                        end if
                    else
                        incoming_groundwater_fraction_current(i_down) = 1
                        incoming_subsurface_fraction_current(i_down) = 0
                        incoming_surface_fraction_current(i_down) = 0
                    end if
                end if
            end if

            !STORE OUTPUT INFORMATION
            inertial_q(i_catch) = q
            !Saves in inertial_q #v1.41
            incremental_q_output(i_catch) = r
            groundwater_q_output(i_catch) = r_groundwater

            !Iteration to find river velocity by inversion of manning eq.
            if (q == 0) then
                flow_velocity(i_catch) = 0
                cycle
            end if
            h_prev = 3.0
            do
                depth_discharge_term = (q*roughness/slope**0.5)**0.6
                depth_geometry_term = (b_river + 2*h_prev)**0.4
                h_curr = depth_discharge_term*depth_geometry_term/b_river
                if (abs(h_curr - h_prev) < 0.005) exit
                h_prev = h_curr
            end do

            flow_velocity(i_catch) = q/(h_curr*b_river)

        end do
    end subroutine route_muskingum_cunge_network
    subroutine route_muskingum_cunge( &
        & i_catch, &
        & q_in, &
        & q_out, &
        & n_reach, &
        & n_step, &
        & c_up_prev, &
        & c_up_curr, &
        & c_down_prev, &
        & has_left_adjust, &
        & left_adjust, &
        & site, &
        & start_time, &
        & input_volume)
        use config, only: &
            & max_muskingum_reach_count, &
            & model_timestep
        use state, only: &
            & incoming_q_boundary, &
            & initial_river_q, &
            & open_water_evaporation_q, &
            & outgoing_q_boundary

        implicit none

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
        ! q_next     routed river discharge at the next reach and timestep [m3/s]
        integer(int32), intent(in) :: i_catch
        integer(int32), intent(in) :: n_reach
        integer(int32), intent(in) :: n_step
        real(real64), intent(in) :: q_in
        real(real64), intent(in) :: c_up_prev
        real(real64), intent(in) :: c_up_curr
        real(real64), intent(in) :: c_down_prev
        real(real64), intent(out) :: q_out
        logical, intent(in) :: has_left_adjust
        integer, intent(in) :: site
        real(real64), intent(in) :: left_adjust(:)
        real(real64), intent(in) :: start_time
        real(real64), intent(out) :: input_volume
        real(real64) :: duration
        real(real64) :: left
        real(real64) :: right
        real(real64) :: available_q
        real(real64) :: correction
        real(real64) :: q_up_previous
        real(real64) :: q_up_current
        integer(int32) :: i_step
        integer(int32) :: i_reach

        real(real64), allocatable :: q(:, :)
        real(real64) :: q_next

        allocate (q(n_reach + 1, n_step + 1))

        if (n_reach > max_muskingum_reach_count) stop &
            & 'MUITOS SUBTRECHOS NA ROTINA MUSK'

        q = 0.0
        outgoing_q_boundary(i_catch, 1) = q_in

        input_volume = 0
        duration = real(model_timestep, real64)/n_step

        !Upstream boundary conditions
        do i_step = 1, n_step + 1
            ! Evaporation has first claim on incoming water.
            q(1, i_step) = max(incoming_q_boundary(i_catch, i_step) - open_water_evaporation_q(i_catch), 0.0)
        end do

        !Initial conditions
        do i_reach = 1, n_reach + 1
            q(i_reach, 1) = initial_river_q(i_catch, i_reach)
        end do

        do i_step = 1, n_step
            left = q(1, i_step)
            right = q(1, i_step + 1)
            if (has_left_adjust) left = max(incoming_q_boundary(i_catch, i_step) + left_adjust(i_step) &
                & - open_water_evaporation_q(i_catch), 0.0_real64)
            if (site > 0) then
                ! The first left endpoint can contain stored reach history before evaporation.
                available_q = incoming_q_boundary(i_catch, i_step) + left_adjust(i_step) - open_water_evaporation_q(i_catch)
                available_q = max(0.0_real64, min(available_q, left, right))
                correction = discharge_correction_volume(site, start_time + (i_step - 1)*duration, duration, &
                    & outgoing_q_boundary(i_catch, i_step), available_q*duration)/duration
                left = max(0.0_real64, left + correction)
                right = max(0.0_real64, right + correction)
                input_volume = input_volume + duration*0.5_real64*(left + right)
            end if
            do i_reach = 1, n_reach
                q_up_previous = q(i_reach, i_step)
                q_up_current = q(i_reach, i_step + 1)
                if (i_reach == 1) then
                    q_up_previous = left
                    q_up_current = right
                end if
                q_next = c_up_prev*q_up_previous + c_up_curr*q_up_current + c_down_prev*q(i_reach + 1, i_step)
                q(i_reach + 1, i_step + 1) = q_next
                !Avoid negative flows
                q(i_reach + 1, i_step + 1) = max(q(i_reach + 1, i_step + 1), 0.0)
            end do
            !Save output flows (all stretches and times)
            outgoing_q_boundary(i_catch, i_step + 1) = q(n_reach + 1, i_step + 1)
        end do

        !Save Initial Condition values to next Muskingum-Cunge simulation
        initial_river_q(i_catch, 1) = incoming_q_boundary(i_catch, n_step + 1)
        do i_reach = 2, n_reach + 1
            initial_river_q(i_catch, i_reach) = q(i_reach, n_step + 1)
        end do

        ! Save last downstream value. This value is returned to route_muskingum_cunge_network
        ! SUBROUTINE.
        q_out = q(n_reach + 1, n_step + 1)

        deallocate (q)
    end subroutine route_muskingum_cunge

end module river_muskingum
