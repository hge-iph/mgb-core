module river_inertial
    use river_inertial_lateral_connections, only: &
        & compute_connection_discharge, &
        & compute_connection_timestep

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    use river_inertial_boundary_conditions, only: &
        & boundary_value, &
        & boundary_integral, &
        & boundary_is_active, &
        & linear_rating_discharge, &
        & record_boundary_exchange
    use river_assimilation, only: &
        & assimilation_value, &
        & observation_is_available, &
        & discharge_correction_volume, &
        & record_assimilation_correction
    use river_inertial_wind_stress, only: compute_wind_source
    implicit none
    private
    public :: prepare_inertial_routing, initialize_inertial_routing, route_inertial_flow

contains

    subroutine route_inertial_flow( &
        & i_step)
        use config, only: &
            & lateral_connections_enabled, &
            & boundary_discharge, &
            & boundary_linear_rating, &
            & boundaries_enabled, &
            & catchment_count, &
            & courant_alpha, &
            & model_timestep, &
            & wind_stress_enabled
        use parameters, only: &
            & wind_azimuth, &
            & wind_direction_series_index, &
            & wind_speed_series_index, &
            & wind_stress_coefficient
        use state, only: &
            & water_surface_elevation
        use forcing, only: &
            & outlet_index, &
            & boundary_condition, &
            & wind_series_count, &
            & wind_series_offset, &
            & wind_series_time, &
            & wind_series_value, &
            & wind_speed_series_offset, &
            & wind_speed_series_count, &
            & wind_speed_series_time, &
            & wind_speed_series_value, &
            & wind_speed
        ! Symbols:
        ! i_step        current model timestep index [1]
        ! dt_route      selected inertial substep [s]
        ! dt_elapsed    elapsed time in the current model step [s]
        ! dt_remaining  model timestep duration [s]
        integer(int32), intent(in) :: i_step
        real(real64) :: dt_elapsed
        real(real64) :: dt_route
        real(real64) :: dt_remaining
        real(real64) :: outer_start
        real(real64) :: start_time
        real(real64) :: wind_source(catchment_count)

        integer :: site
        logical :: limit_transfers

        limit_transfers = lateral_connections_enabled == 1
        if (boundaries_enabled == 1) then
            do site = 1, catchment_count
                if (outlet_index(site) == 0) cycle
                if (boundary_condition(outlet_index(site)) == boundary_discharge .or. &
                    & boundary_condition(outlet_index(site)) == boundary_linear_rating) limit_transfers = .true.
            end do
        end if
        outer_start = real(i_step - 1, real64)*real(model_timestep, real64)
        wind_source = 0
        if (wind_stress_enabled == 1) then
            if (allocated(wind_speed_series_index)) then
                call compute_wind_source( &
                    & wind_azimuth, &
                    & wind_stress_coefficient, &
                    & wind_direction_series_index, &
                    & wind_series_offset, &
                    & wind_series_count, &
                    & wind_series_time, &
                    & wind_series_value, &
                    & wind_speed, &
                    & outer_start, &
                    & wind_source, &
                    & wind_speed_series_index, &
                    & wind_speed_series_offset, &
                    & wind_speed_series_count, &
                    & wind_speed_series_time, &
                    & wind_speed_series_value)
            else
                call compute_wind_source( &
                    & wind_azimuth, &
                    & wind_stress_coefficient, &
                    & wind_direction_series_index, &
                    & wind_series_offset, &
                    & wind_series_count, &
                    & wind_series_time, &
                    & wind_series_value, &
                    & wind_speed, &
                    & outer_start, &
                    & wind_source)
            end if
        end if
        dt_elapsed = 0
        dt_remaining = real(model_timestep, real64)
        do while (dt_elapsed < dt_remaining)
            start_time = outer_start + dt_elapsed
            call calculate_inertial_timestep( &
                & start_time, &
                & dt_route)
            if (lateral_connections_enabled == 1) call compute_connection_timestep( &
                & water_surface_elevation, courant_alpha, dt_route)
            dt_route = min(dt_route, dt_remaining - dt_elapsed)
            if (dt_route <= 0) error stop 'Nonpositive routing timestep'
            call calculate_inertial_discharge( &
                & dt_route, &
                & wind_source, &
                & start_time)
            if (limit_transfers) call exchange_lateral_flow(dt_route, start_time)
            call record_inertial_transfers( &
                & start_time, &
                & dt_route)
            dt_elapsed = dt_elapsed + dt_route
            call update_inertial_continuity( &
                & start_time, &
                & dt_route, &
                & dt_elapsed, &
                & dt_remaining)
        end do
    end subroutine route_inertial_flow

    subroutine exchange_lateral_flow( &
        & dt, &
        & start_time)
        use config, only: &
            & lateral_connections_enabled, &
            & boundary_discharge, &
            & boundary_linear_rating, &
            & catchment_count, &
            & first_subbasin, &
            & last_subbasin, &
            & model_timestep
        use parameters, only: &
            & connection_count, &
            & connection_from_catchment, &
            & connection_to_catchment, &
            & routing_downstream_catchment
        use state, only: &
            & connection_q, &
            & catchment_q_current, &
            & current_flooded_area, &
            & floodplain_infiltration, &
            & flow_velocity, &
            & inertial_q, &
            & neighbor_q, &
            & outgoing_q_current, &
            & potential_open_water_et, &
            & previous_water_volume, &
            & throughfall, &
            & water_depth, &
            & water_surface_elevation
        use forcing, only: &
            & outlet_index, &
            & boundary_condition
        use attributes, only: &
            & bankfull_depth, &
            & catchment_subbasin
        real(real64), intent(in) :: start_time
        integer :: site
        real(real64), intent(in) :: dt
        real(real64) :: withdrawals(catchment_count)
        real(real64) :: factor(catchment_count)
        real(real64) :: available
        integer :: cell
        integer :: downstream
        integer :: donor
        integer :: face
        integer :: first
        integer :: last

        if (lateral_connections_enabled == 1) call compute_connection_discharge( &
            & bankfull_depth, &
            & water_depth, &
            & water_surface_elevation, &
            & dt, &
            & connection_q)
        ! An explicit substep can spend stored and locally supplied water once per donor.
        withdrawals = 0
        do cell = 1, catchment_count
            if (catchment_subbasin(cell) < first_subbasin .or. catchment_subbasin(cell) > last_subbasin) cycle
            donor = cell
            if (inertial_q(cell) < 0) donor = routing_downstream_catchment(cell)
            if (donor > 0) withdrawals(donor) = withdrawals(donor) + abs(inertial_q(cell))
        end do
        do face = 1, connection_count
            donor = connection_from_catchment(face)
            if (connection_q(face) < 0) donor = connection_to_catchment(face)
            withdrawals(donor) = withdrawals(donor) + abs(connection_q(face))
        end do
        factor = 1
        do cell = 1, catchment_count
            if (withdrawals(cell) <= 0) cycle
            if (lateral_connections_enabled == 0) then
                site = outlet_index(cell)
                if (site == 0) cycle
                if (boundary_condition(site) /= boundary_discharge .and. &
                    & boundary_condition(site) /= boundary_linear_rating) cycle
                if (.not. boundary_is_active(site, start_time)) cycle
            end if
            available = previous_water_volume(cell)/dt + catchment_q_current(cell) - &
                & (potential_open_water_et(cell) + floodplain_infiltration(cell) - throughfall(cell))* &
                & current_flooded_area(cell)*1000.0_real64/model_timestep
            factor(cell) = min(1.0_real64, max(0.0_real64, available)/withdrawals(cell))
        end do
        do cell = 1, catchment_count
            if (catchment_subbasin(cell) < first_subbasin .or. catchment_subbasin(cell) > last_subbasin) cycle
            downstream = routing_downstream_catchment(cell)
            donor = cell
            if (inertial_q(cell) < 0) donor = downstream
            if (donor <= 0) cycle
            inertial_q(cell) = inertial_q(cell)*factor(donor)
            outgoing_q_current(cell) = inertial_q(cell)
            flow_velocity(cell) = real(flow_velocity(cell)*factor(donor), real32)
        end do
        neighbor_q = 0
        do face = 1, connection_count
            first = connection_from_catchment(face)
            last = connection_to_catchment(face)
            donor = first
            if (connection_q(face) < 0) donor = last
            connection_q(face) = connection_q(face)*factor(donor)
            neighbor_q(first) = neighbor_q(first) - connection_q(face)
            neighbor_q(last) = neighbor_q(last) + connection_q(face)
        end do
    end subroutine exchange_lateral_flow

    subroutine record_inertial_transfers( &
        & start_time, &
        & duration)
        use config, only: &
            & boundary_discharge, &
            & boundary_linear_rating, &
            & boundaries_enabled, &
            & catchment_count, &
            & first_subbasin, &
            & last_subbasin
        use state, only: &
            & channel_forward_volume, &
            & channel_reverse_volume, &
            & inertial_q, &
            & water_surface_elevation
        use forcing, only: &
            & outlet_index, &
            & boundary_condition
        use attributes, only: &
            & catchment_subbasin
        real(real64), intent(in) :: start_time
        real(real64), intent(in) :: duration
        real(real64) :: requested
        integer :: site
        integer :: i_catch
        real(real64) :: volume

        do i_catch = 1, catchment_count
            if (catchment_subbasin(i_catch) < first_subbasin .or. &
                & catchment_subbasin(i_catch) > last_subbasin) cycle
            volume = inertial_q(i_catch)*duration
            if (boundaries_enabled == 1) then
                site = outlet_index(i_catch)
                if (site > 0) then
                    requested = volume
                    if (boundary_condition(site) == boundary_discharge .and. boundary_is_active(site, start_time)) &
                        & requested = boundary_integral(site, start_time, start_time + duration)
                    if (boundary_condition(site) == boundary_linear_rating) &
                        & requested = duration*linear_rating_discharge(site, water_surface_elevation(i_catch))
                    call record_boundary_exchange( &
                        & site, &
                        & requested, &
                        & volume)
                end if
            end if
            channel_forward_volume(i_catch) = channel_forward_volume(i_catch) + max(volume, 0.0_real64)
            channel_reverse_volume(i_catch) = channel_reverse_volume(i_catch) + max(-volume, 0.0_real64)
        end do
    end subroutine record_inertial_transfers
    subroutine prepare_inertial_routing
        use parameters, only: &
            & routing_downstream_catchment
        use attributes, only: &
            & downstream_catchment

        implicit none
        call build_flood_topology
        call build_floodplain_tables
        routing_downstream_catchment = downstream_catchment
    end subroutine prepare_inertial_routing
    subroutine build_flood_topology
        use config, only: &
            & catchment_count
        use parameters, only: &
            & upstream_topology
        use attributes, only: &
            & downstream_catchment

        implicit none

        ! Symbols:
        ! i_catch   catchment index [1]
        ! i_down    downstream-catchment index [1]
        ! i_up_slot upstream-topology slot index [1]
        integer(int32) :: i_catch
        integer(int32) :: i_down
        integer(int32) :: i_up_slot

        upstream_topology = 0

        do i_catch = 1, catchment_count
            i_down = downstream_catchment(i_catch)
            !Identifying the downstream catchment of i_catch
            if (i_down < 0) cycle
            !This catchment is a outlet
            upstream_topology(i_down, 1) = upstream_topology(i_down, 1) + 1
            i_up_slot = upstream_topology(i_down, 1)
            upstream_topology(i_down, 1 + i_up_slot) = i_catch
        end do
    end subroutine build_flood_topology
    subroutine build_floodplain_tables
        use config, only: &
            & catchment_count
        use parameters, only: &
            & area_table, &
            & stage_table, &
            & volume_table
        use attributes, only: &
            & bankfull_depth, &
            & floodplain_area, &
            & floodplain_bottom_elevation, &
            & floodplain_elevation, &
            & floodplain_point_count, &
            & river_length, &
            & river_width

        implicit none

        ! Symbols:
        ! i_catch  catchment index [1]
        ! i_point  floodplain-point index [1]
        ! dz       elevation increment [m]
        ! dv       volume increment [m3]
        ! a_prev   preceding floodplain area [km2]
        ! a_curr   current floodplain area [km2]
        ! first_level_depth first floodplain elevation interval [m]
        ! first_level_volume first floodplain volume increment [m3]
        integer(int32) :: i_catch
        integer(int32) :: i_point
        real(real64) :: dz
        real(real64) :: dv
        real(real64) :: a_prev
        real(real64) :: a_curr
        real(real64) :: first_level_volume
        real(real64) :: first_level_depth

        do i_catch = 1, catchment_count

            ! The first three points describe the channel and first floodplain level.
            stage_table(1, i_catch) = floodplain_bottom_elevation(i_catch) - bankfull_depth(i_catch)
            volume_table(1, i_catch) = 0.0
            area_table(1, i_catch) = real(river_width(i_catch), real64)*real(river_length(i_catch), real64)/1000.0
            stage_table(2, i_catch) = floodplain_bottom_elevation(i_catch)
            volume_table(2, i_catch) = dble(river_width(i_catch))*bankfull_depth(i_catch)*dble(river_length(i_catch))*1000.0
            area_table(2, i_catch) = area_table(1, i_catch)
            stage_table(3, i_catch) = floodplain_elevation(1, i_catch)
            area_table(3, i_catch) = max(area_table(2, i_catch), floodplain_area(1, i_catch))

            first_level_depth = stage_table(3, i_catch) - stage_table(2, i_catch)
            first_level_volume = 0.5*(floodplain_area(1, i_catch) + 0.0)*first_level_depth*1000000.0
            volume_table(3, i_catch) = volume_table(2, i_catch) + first_level_volume

            ! Integrate later levels with the trapezoidal rule.
            do i_point = 1, floodplain_point_count(i_catch) - 1
                stage_table(i_point + 3, i_catch) = floodplain_elevation(i_point + 1, i_catch)
                area_table(i_point + 3, i_catch) = floodplain_area(i_point + 1, i_catch)
                dz = floodplain_elevation(i_point + 1, i_catch) - floodplain_elevation(i_point, i_catch)
                a_prev = floodplain_area(i_point, i_catch)
                a_curr = floodplain_area(i_point + 1, i_catch)
                dv = dz*1000000.0*((a_prev + a_curr)*0.5)
                volume_table(i_point + 3, i_catch) = volume_table(i_point + 2, i_catch) + dv
            end do

        end do
    end subroutine build_floodplain_tables
    subroutine initialize_inertial_routing
        use config, only: &
            & catchment_count
        use parameters, only: &
            & area_table, &
            & reference_q, &
            & stage_table, &
            & volume_table
        use state, only: &
            & current_flooded_area, &
            & current_water_volume, &
            & grace_total_water_storage, &
            & inertial_q, &
            & neighbor_q, &
            & previous_water_volume, &
            & stage_table_index, &
            & water_depth, &
            & water_surface_elevation
        use attributes, only: &
            & catchment_area, &
            & floodplain_point_count, &
            & n_manning, &
            & river_length, &
            & river_slope, &
            & river_width

        implicit none

        ! Symbols:
        ! i_catch catchment index [1]
        ! c_r       hydraulic rating-curve scale [m^0.2 s^0.6]
        ! e_r       hydraulic rating-curve exponent [1]
        ! q         routed river discharge [m3/s]
        ! v         river-water volume [m3]
        ! a         flooded area [km2]
        ! n_points  stage-area table point count [1]
        integer(int32) :: i_catch
        integer(int32) :: n_points
        real(real64) :: c_r
        real(real64) :: e_r
        real(real64) :: q
        real(real64) :: v
        real(real64) :: a

        neighbor_q = 0.0
        grace_total_water_storage = 0.0

        do i_catch = 1, catchment_count

            c_r = (n_manning(i_catch)*(real(river_width(i_catch), real64)**(2.0/3.0)))**0.6/((river_slope(i_catch)**0.5)**0.6)
            e_r = 0.6
            q = reference_q(i_catch)
            n_points = floodplain_point_count(i_catch) + 2
            inertial_q(i_catch) = q
            water_depth(i_catch) = c_r*(q**e_r)/real(river_width(i_catch), real64) + 0.00001
            water_surface_elevation(i_catch) = stage_table(1, i_catch) + water_depth(i_catch)
            previous_water_volume(i_catch) = water_depth(i_catch)*real(river_width(i_catch), real64)*(river_length(i_catch)*1000.)
            v = previous_water_volume(i_catch)
            a = linear_interpolate(volume_table(:, i_catch), area_table(:, i_catch), n_points, v)
            current_water_volume(i_catch) = v
            current_flooded_area(i_catch) = max(a, catchment_area(i_catch))
            stage_table_index(i_catch) = 1

        end do
    end subroutine initialize_inertial_routing
    subroutine calculate_inertial_timestep( &
        & start_time, &
        & dt_route)
        use config, only: &
            & boundaries_enabled, &
            & boundary_stage, &
            & boundary_linear_rating, &
            & catchment_count, &
            & courant_alpha, &
            & first_subbasin, &
            & gravity, &
            & last_subbasin, &
            & model_timestep
        use parameters, only: &
            & stage_table
        use state, only: &
            & water_depth
        use forcing, only: &
            & outlet_index, &
            & outlet_slope, &
            & outlet_offset, &
            & boundary_condition
        use attributes, only: &
            & bankfull_depth, &
            & catchment_subbasin, &
            & river_length

        implicit none

        real(real64), intent(in) :: start_time
        ! Symbols:
        ! i_catch      catchment index [1]
        ! i_sub        subbasin index [1]
        ! h_max        flow depth used by the CFL condition [m]
        ! dt_route     selected inertial timestep [s]
        ! dt_cand      candidate inertial timestep [s]
        ! dt_min       minimum timestep bound [s]
        ! dt_cfl       CFL timestep candidate [s]
        ! dt_max       maximum timestep bound [s]
        integer :: site
        real(real64), intent(out) :: dt_route
        integer(int32) :: i_catch
        integer(int32) :: i_sub
        real(real64) :: h_max
        real(real64) :: dt_min
        real(real64) :: dt_cand
        real(real64) :: dt_cfl
        real(real64) :: dt_max

        dt_cand = real(model_timestep, real64)

        do i_catch = 1, catchment_count
            !Catchment loop

            i_sub = catchment_subbasin(i_catch)
            if ((i_sub < first_subbasin) .or. (i_sub > last_subbasin)) cycle
            ! Manual controls for specialized calibration

            ! MAX H to calculates the time-step of Inertial model:
            h_max = (water_depth(i_catch))
            if (boundaries_enabled == 1) then
                site = outlet_index(i_catch)
                if (site /= 0) then
                    if (boundary_condition(site) == boundary_stage .and. boundary_is_active(site, start_time)) then
                        h_max = max(h_max, boundary_value(site, start_time) - stage_table(1, i_catch))
                    elseif (boundary_condition(site) /= boundary_linear_rating .and. &
                        & outlet_slope(site) <= 1.e-12_real64) then
                        h_max = max(h_max, bankfull_depth(i_catch) + outlet_offset(site))
                    end if
                end if
            end if
            ! Correct if equal to zero:
            h_max = max(h_max, 0.001)
            ! Compute time interval:
            dt_cfl = courant_alpha*river_length(i_catch)*1000./(gravity*h_max)**0.5
            if (dt_cfl < dt_cand) dt_cand = dt_cfl
        end do

        ! Do not exceed the main model timestep.
        dt_max = real(model_timestep, real64)
        dt_min = dt_cand
        dt_route = min(dt_max, dt_min)
    end subroutine calculate_inertial_timestep
    subroutine calculate_inertial_discharge( &
        & dt_route, &
        & wind_source, &
        & start_time)
        use config, only: &
            & thread_count, &
            & boundary_discharge, &
            & boundary_linear_rating, &
            & boundaries_enabled, &
            & boundary_stage, &
            & catchment_count, &
            & downstream_water_surface_slope, &
            & first_subbasin, &
            & gravity, &
            & last_subbasin
        use parameters, only: &
            & routing_downstream_catchment, &
            & stage_table
        use state, only: &
            & flow_velocity, &
            & inertial_q, &
            & outgoing_q_current, &
            & water_depth
        use forcing, only: &
            & outlet_index, &
            & outlet_slope, &
            & outlet_offset, &
            & boundary_condition
        use attributes, only: &
            & bankfull_depth, &
            & catchment_subbasin, &
            & n_manning, &
            & river_length, &
            & river_width

        use omp_lib

        implicit none

        real(real64), intent(in) :: dt_route
        real(real64), intent(in), optional :: wind_source(:)
        real(real64), intent(in) :: start_time
        real(real64) :: slope
        real(real64) :: offset
        real(real64) :: target
        ! Symbols:
        ! i_catch       catchment index [1]
        ! i_sub         subbasin index [1]
        ! i_down        downstream-catchment index [1]
        ! z_up          upstream bed elevation [m]
        ! z_down        downstream bed elevation [m]
        ! y_up          upstream water-surface elevation [m]
        ! y_down        downstream water-surface elevation [m]
        ! h_flow        flow depth [m]
        ! dx            flow-path length [m]
        ! b_flow        river-flow width [m]
        ! n_flow         Manning roughness [s/m^(1/3)]
        ! q_width_prev   previous discharge per unit width [m2/s]
        ! s_flow         water-surface slope [1]
        ! q              updated discharge [m3/s]
        ! q_numerator   inertial-equation momentum numerator [m2/s]
        ! q_denominator inertial-equation friction denominator [1]
        integer :: site

        ! z_up          upstream bed elevation [m]
        ! z_down        downstream bed elevation [m]
        ! y_up          upstream water-surface elevation [m]
        ! y_down        downstream water-surface elevation [m]
        ! h_flow        flow depth [m]
        ! dx            flow-path length [m]
        ! b_flow        river-flow width [m]
        ! n_flow         Manning roughness [s/m^(1/3)]
        ! q_width_prev   previous discharge per unit width [m2/s]
        ! s_flow         water-surface slope [1]
        ! q              updated discharge [m3/s]
        ! q_numerator   inertial-equation momentum numerator [m2/s]
        ! q_denominator inertial-equation friction denominator [1]

        integer(int32) :: i_catch
        integer(int32) :: i_sub
        integer(int32) :: i_down
        real(real64) :: z_up
        real(real64) :: z_down
        real(real64) :: y_up
        real(real64) :: y_down
        real(real64) :: h_flow
        real(real64) :: dx
        real(real64) :: b_flow
        real(real64) :: n_flow
        real(real64) :: q_width_prev
        real(real64) :: s_flow
        real(real64) :: q
        real(real64) :: q_numerator
        real(real64) :: q_denominator

        !Start catchment loop
        !$omp parallel num_threads(thread_count)

        !$omp do &
        !$omp& private(site,slope,offset,target) &
        !$omp& private(i_sub,y_up,y_down,z_up,z_down,i_down,h_flow,dx,b_flow,n_flow,q_width_prev,s_flow,q, &
        !$omp& q_numerator,q_denominator)
        do i_catch = 1, catchment_count

            ! Manual controls for specialized calibration
            i_sub = catchment_subbasin(i_catch)
            if ((i_sub < first_subbasin) .or. (i_sub > last_subbasin)) cycle

            ! Bottom level and water level of i_catch catchment:
            z_up = stage_table(1, i_catch)
            y_up = water_depth(i_catch) + z_up

            ! Bottom level and water level of downstream i_catch catchment:
            i_down = routing_downstream_catchment(i_catch)

            ! Negative downstream indices identify external outlets.
            site = 0
            if (i_down < 0) then

                slope = downstream_water_surface_slope
                offset = 0
                if (boundaries_enabled == 1) site = outlet_index(i_catch)
                if (site /= 0) then
                    slope = outlet_slope(site)
                    offset = outlet_offset(site)
                end if
                if (slope <= 0.000000000001) then
                    ! If slope = 0.00, water is reaching Oceans/Endorreic Lakes -> Fixed level
                    ! condition !
                    z_down = z_up
                    y_down = real(bankfull_depth(i_catch), real64) + z_down + offset
                else
                    ! Use the configured downstream boundary condition.
                    z_down = z_up - slope*real(river_length(i_catch)*1000., real64)
                    y_down = y_up - slope*real(river_length(i_catch)*1000., real64)
                end if

                if (site /= 0) then
                    if (boundary_condition(site) == boundary_stage .and. boundary_is_active(site, start_time)) then
                        z_down = z_up
                        y_down = boundary_value(site, start_time)
                    end if
                end if
            else
                !Computes downstream water elevation
                z_down = stage_table(1, i_down)
                y_down = water_depth(i_down) + z_down
            end if

            ! Calculates the h_flow variable:
            h_flow = max(y_down, y_up) - max(z_down, z_up)
            h_flow = max(h_flow, 0.0)

            if (i_down > 0) then
                dx = real(river_length(i_catch)*1000., real64) + real(river_length(i_down)*1000., real64)
                dx = dx/2.
                ! Flow through this reach uses its own channel width.
                b_flow = real(river_width(i_catch), real64)
            else

                !Considering the upstream length
                dx = real(river_length(i_catch)*1000., real64)
                b_flow = real(river_width(i_catch), real64)
            end if

            !River manning coefficient
            n_flow = n_manning(i_catch)

            ! Flow in the last time-step
            q_width_prev = inertial_q(i_catch)/b_flow
            ! in m2/s

            ! Water table slope:
            s_flow = -(y_up - y_down)/dx

            ! Calculates flow from Inertial equation (m2/s) for each i_catch:
            if (h_flow > 0.0) then
                q_numerator = q_width_prev - gravity*dt_route*h_flow*s_flow
                if (present(wind_source)) then
                    if (wind_source(i_catch) /= 0) q_numerator = q_numerator + dt_route*wind_source(i_catch)
                end if
                q_denominator = 1.+gravity*dt_route*h_flow*n_flow*n_flow*abs(q_width_prev)/(h_flow**(10.0/3.0))
                q = q_numerator/q_denominator
                q = q*b_flow
                !(m3/s)

                !Froude limiter for supercritical flow conditions

                if (q > 0) then
                    q = min(q, b_flow*(h_flow**1.5)*9.81**0.5)
                    !avoid supercritical flow
                else
                    q = max(q, -b_flow*(h_flow**1.5)*9.81**0.5)
                    !avoid supercritical flow
                end if

            else
                q = 0.0
            end if

            if (site /= 0) then
                if (boundary_condition(site) == boundary_discharge .and. boundary_is_active(site, start_time)) then
                    target = boundary_integral(site, start_time, start_time + dt_route)/dt_route
                    q = target
                end if
                if (boundary_condition(site) == boundary_linear_rating) q = linear_rating_discharge(site, y_up)
            end if
            ! Updates variable flow inertial:
            inertial_q(i_catch) = q
            ! in m3/s
            outgoing_q_current(i_catch) = inertial_q(i_catch)
            ! in m3/s
            if (h_flow > 0) then
                flow_velocity(i_catch) = real(q/(b_flow*h_flow), real32)
            else
                flow_velocity(i_catch) = 0
            end if
            !Flow velocity
        end do
        !$omp end do
        !$omp end parallel
    end subroutine calculate_inertial_discharge
    subroutine update_inertial_continuity( &
        & start_time, &
        & dt_route, &
        & dt_elapsed, &
        & dt_remaining)
        use config, only: &
            & thread_count, &
            & assimilation_enabled, &
            & catchment_count, &
            & first_subbasin, &
            & last_subbasin, &
            & model_timestep
        use parameters, only: &
            & area_table, &
            & stage_table, &
            & upstream_topology, &
            & volume_table
        use state, only: &
            & catchment_q_current, &
            & current_flooded_area, &
            & current_water_volume, &
            & et_output, &
            & floodplain_infiltration, &
            & inertial_q, &
            & neighbor_q, &
            & open_water_et_output, &
            & potential_open_water_et, &
            & previous_water_volume, &
            & stage_table_index, &
            & surface_water_output, &
            & throughfall, &
            & total_water_storage, &
            & water_depth, &
            & water_surface_elevation
        use attributes, only: &
            & catchment_area, &
            & catchment_subbasin, &
            & floodplain_point_count

        use omp_lib

        implicit none

        real(real64), intent(in) :: dt_route
        real(real64), intent(in) :: start_time
        real(real64), intent(in) :: dt_elapsed
        real(real64), intent(in) :: dt_remaining

        ! Symbols:
        ! i_catch       catchment index [1]
        ! i_sub         subbasin index [1]
        ! n_up          upstream-catchment count [1]
        ! r             catchment runoff entering the river [m3/s]
        ! q             routed river discharge [m3/s]
        ! q_up          total upstream river discharge [m3/s]
        ! q_neighbor    net lateral river discharge [m3/s]
        ! q_net         net horizontal discharge into river storage [m3/s]
        ! p             precipitation [mm per model timestep]
        ! d_et          potential open-water evaporation [mm per model timestep]
        ! d_infil       floodplain infiltration [mm per model timestep]
        ! d_vertical    net vertical water-loss depth [mm per model timestep]
        ! a_flood       flooded area [km2]
        ! a_catch       catchment area [km2]
        ! v_prev        previous river-water volume [m3]
        ! v             updated river-water volume [m3]
        ! d_et_output   open-water evaporation output depth [mm per model timestep]
        ! d_storage     river-storage output depth [mm]
        ! y             interpolated water-surface elevation [m]
        ! a             interpolated flooded area [km2]
        integer(int32) :: i_catch
        integer(int32) :: i_sub
        integer(int32) :: n_up
        real(real64) :: q_up
        real(real64) :: q_net
        real(real64) :: y
        real(real64) :: a
        real(real64) :: r
        real(real64) :: q
        real(real64) :: q_neighbor
        real(real64) :: p
        real(real64) :: d_et
        real(real64) :: d_infil
        real(real64) :: d_vertical
        real(real64) :: a_flood
        real(real64) :: a_catch
        real(real64) :: v_prev
        real(real64) :: v
        real(real64) :: d_et_output
        real(real64) :: d_storage

        surface_water_output = 0.0

        !$omp parallel num_threads(thread_count)
        !$omp do &
        !$omp& private(i_sub,n_up,r,q,q_up,q_neighbor,q_net,p,d_et,d_infil,d_vertical,a_flood,a_catch,v_prev,v, &
        !$omp& d_et_output,d_storage,a,y)
        do i_catch = 1, catchment_count

            i_sub = catchment_subbasin(i_catch)
            if ((i_sub < first_subbasin) .or. (i_sub > last_subbasin)) cycle
            ! Manual controls for specialized calibration

            r = catchment_q_current(i_catch)
            q = inertial_q(i_catch)
            q_neighbor = neighbor_q(i_catch)
            p = throughfall(i_catch)
            d_et = potential_open_water_et(i_catch)
            d_infil = floodplain_infiltration(i_catch)
            a_flood = current_flooded_area(i_catch)
            a_catch = catchment_area(i_catch)
            v_prev = previous_water_volume(i_catch)

            !Number of upstream catchments of i_catch
            n_up = upstream_topology(i_catch, 1)

            !Sum of downstream i_catch flows
            if (upstream_topology(i_catch, 1) == 0) then
                q_up = 0.0
            else
                q_up = sum(inertial_q(upstream_topology(i_catch, 2:1 + n_up)))
            end if

            ! Accepted face transfers enter both endpoint balances with opposite signs.
            d_vertical = d_et + d_infil - p
            q_net = q_up + r - q + q_neighbor
            v = v_prev + dt_route*q_net - d_vertical*dt_route*a_flood*1000000.0/(model_timestep*1000.)
            v = max(v, 0.0_real64)
            if (assimilation_enabled == 1) then
                call assimilate_storage( &
                    & i_catch, &
                    & start_time, &
                    & dt_route, &
                    & q, &
                    & v)
            end if
            current_water_volume(i_catch) = v

                !!Added to include evaporation of open waters from floodplain dynamics
            d_et_output = ((d_et*dt_route*a_flood*1000000.0/(model_timestep*1000.))/(a_catch*1000))
            et_output(i_catch) = et_output(i_catch) + d_et_output
            ! mm per model timestep
            open_water_et_output(i_catch) = open_water_et_output(i_catch) + d_et_output
            call interpolate_stage_area( &
                & current_water_volume, &
                & volume_table, &
                & stage_table_index, &
                & i_catch, &
                & stage_table, &
                & area_table, &
                & floodplain_point_count, &
                & catchment_count, &
                & y, &
                & a)

            current_flooded_area(i_catch) = min(a, catchment_area(i_catch))

            !Updates variables:
            water_surface_elevation(i_catch) = max(y, stage_table(1, i_catch) + 0.001)

            !Calculates depth
            water_depth(i_catch) = water_surface_elevation(i_catch) - stage_table(1, i_catch)

            !Updates the volume
            previous_water_volume(i_catch) = current_water_volume(i_catch)

            if (dt_elapsed/dt_remaining == 1) then

                !Update Terrestrial Water Storage at the end of inertial loop
                d_storage = real(current_water_volume(i_catch)/real(a_catch*1000.0, real64), real32)
                total_water_storage(i_catch) = total_water_storage(i_catch) + d_storage
                surface_water_output(i_catch) = surface_water_output(i_catch) + d_storage

            end if

        end do
        !$omp end do
        !$omp end parallel
    end subroutine update_inertial_continuity
    subroutine assimilate_storage( &
        & i_catch, &
        & start_time, &
        & duration, &
        & q, &
        & volume)
        use config, only: &
            & boundary_stage
        use parameters, only: &
            & area_table, &
            & stage_table, &
            & volume_table
        use forcing, only: &
            & assimilation_index_by_catchment, &
            & assimilation_condition
        use attributes, only: &
            & floodplain_point_count
        integer, intent(in) :: i_catch
        real(real64), intent(in) :: start_time
        real(real64), intent(in) :: duration
        real(real64), intent(in) :: q
        real(real64), intent(inout) :: volume
        integer :: index
        integer :: last
        real(real64) :: level
        real(real64) :: target
        real(real64) :: correction

        index = assimilation_index_by_catchment(i_catch)
        if (index == 0) return
        if (assimilation_condition(index) == boundary_stage) then
            target = volume
            if (observation_is_available(index, start_time)) then
                level = assimilation_value(index, start_time)
                last = floodplain_point_count(i_catch) + 2
                if (level <= stage_table(1, i_catch)) then
                    target = 0
                elseif (level > stage_table(last, i_catch)) then
                    target = volume_table(last, i_catch) &
                        & + (level - stage_table(last, i_catch))*area_table(last, i_catch)*1.e6_real64
                else
                    target = linear_interpolate(stage_table(:, i_catch), volume_table(:, i_catch), last, level)
                end if
            end if
            correction = stage_correction_volume(index, start_time, duration, target, volume)
        else
            correction = discharge_correction_volume(index, start_time, duration, q, volume)
        end if
        volume = volume + correction
    end subroutine assimilate_storage

    function stage_correction_volume( &
        & index, &
        & start_time, &
        & duration, &
        & target, &
        & available_volume) result(applied)
        use state, only: &
            & assimilation_flow
        use forcing, only: &
            & assimilation_catchment, &
            & assimilation_response_time
        integer, intent(in) :: index
        real(real64), intent(in) :: start_time
        real(real64), intent(in) :: duration
        real(real64), intent(in) :: target
        real(real64), intent(in) :: available_volume
        real(real64) :: applied
        real(real64) :: requested
        integer :: cell
        logical :: observed
        cell = assimilation_catchment(index)
        observed = observation_is_available(index, start_time)
        if (observed) then
            requested = duration/(assimilation_response_time(index) + duration)*(target - available_volume)
        else
            requested = duration*assimilation_flow(cell)
        end if
        applied = max(-available_volume, requested)
        call record_assimilation_correction( &
            & index, &
            & requested, &
            & applied)
        if (observed) assimilation_flow(cell) = applied/duration
    end function stage_correction_volume

    subroutine interpolate_stage_area( &
        & v, &
        & vt, &
        & j_stage, &
        & i_catch, &
        & st, &
        & at, &
        & n_pts, &
        & n_catch, &
        & y, &
        & a)
        use parameters, only: &
            & stage_table

        implicit none

        ! Symbols:
        ! i_catch catchment index [1]
        ! n_catch catchment table count [1]
        ! j_stage current stage-table index [1]
        ! n_pts   stage-table point count [1]
        ! v       current water volume [m3]
        ! vt      tabulated water volume [m3]
        ! st      tabulated stage [m]
        ! at      tabulated flooded area [km2]
        ! f       interpolation fraction [1]
        ! y       interpolated stage [m]
        ! a       interpolated flooded area [km2]
        ! dv      tabulated volume interval [m3]
        ! v_excess volume above the tabulated range [m3]
        integer(int32), intent(in) :: i_catch
        integer(int32), intent(in) :: n_catch
        integer(int32), intent(in) :: n_pts(n_catch)
        integer(int32), intent(inout) :: j_stage(n_catch)
        real(real64), intent(in) :: v(n_catch)
        real(real64), intent(in) :: vt(102, n_catch)
        real(real64), intent(in) :: st(102, n_catch)
        real(real64), intent(in) :: at(102, n_catch)
        real(real64), intent(out) :: y
        real(real64), intent(out) :: a
        real(real64) :: f
        real(real64) :: dv
        real(real64) :: v_excess

        do
            if ((v(i_catch) >= vt(j_stage(i_catch), i_catch)) .and. &
                & (v(i_catch) <= vt(j_stage(i_catch) + 1, i_catch))) then

                dv = vt(j_stage(i_catch) + 1, i_catch) - vt(j_stage(i_catch), i_catch)
                f = (v(i_catch) - vt(j_stage(i_catch), i_catch))/dv
                y = st(j_stage(i_catch), i_catch) + (st(j_stage(i_catch) + 1, i_catch) - st(j_stage(i_catch), i_catch))*f
                a = at(j_stage(i_catch), i_catch) + (at(j_stage(i_catch) + 1, i_catch) - at(j_stage(i_catch), i_catch))*f

                exit

            elseif (v(i_catch) > vt(j_stage(i_catch) + 1, i_catch)) then
                j_stage(i_catch) = j_stage(i_catch) + 1

                !Check for outside (upper) table bounds
                if (j_stage(i_catch) > (n_pts(i_catch) + 1)) then

                    ! In this case, an extrapolation is needed. We consider a constant flooded area
                    ! over
                    ! the upper bound in stage_table
                    ! Calculates the difference (dV) between the actual volume and maximum volume
                    ! of the stage-area table.
                    ! area-volume table
                    ! Level is computed as Zmax + dV/Amax, where A is assumed to be constant in this
                    ! interval.

                    v_excess = v(i_catch) - vt(j_stage(i_catch), i_catch)
                    y = st(j_stage(i_catch), i_catch) + v_excess/(at(j_stage(i_catch), i_catch)*1000000.0)
                    !a remains unchanged
                    a = at(j_stage(i_catch), i_catch)

                    ! Avoids access violation of array upper bounds when calling this subroutine.
                    ! again)
                    j_stage(i_catch) = j_stage(i_catch) - 1
                    exit
                end if

            else
                j_stage(i_catch) = j_stage(i_catch) - 1
            end if

        end do

    end subroutine interpolate_stage_area

    function linear_interpolate( &
        & x_values, &
        & y_values, &
        & point_count, &
        & query_x)
        implicit none

        integer(int32), intent(in) :: point_count
        real(real64), intent(in) :: x_values(point_count)
        real(real64), intent(in) :: y_values(point_count)
        real(real64), intent(in) :: query_x
        real(real64) :: linear_interpolate
        integer(int32) :: upper_index
        integer(int32) :: lower_index
        real(real64) :: x_lower
        real(real64) :: x_upper
        real(real64) :: y_lower
        real(real64) :: y_upper

        ! x_lower    lower tabulated coordinate [same units as query_x]
        ! x_upper    upper tabulated coordinate [same units as query_x]
        ! y_lower    lower tabulated value [units of y_values]
        ! y_upper    upper tabulated value [units of y_values]

        do upper_index = 2, point_count
            x_upper = x_values(upper_index)
            y_upper = y_values(upper_index)
            if (query_x < x_upper) then
                ! Interpolate, or extrapolate below the first tabulated value.
                lower_index = upper_index - 1
                x_lower = x_values(lower_index)
                y_lower = y_values(lower_index)
                linear_interpolate = y_lower + (y_upper - y_lower)*(query_x - x_lower)/(x_upper - x_lower)
                exit
            elseif (query_x == x_upper) then
                linear_interpolate = y_upper
                exit
            elseif (upper_index == point_count) then
                ! Extrapolate above the final tabulated value.
                lower_index = upper_index - 1
                x_lower = x_values(lower_index)
                y_lower = y_values(lower_index)
                linear_interpolate = y_lower + (y_upper - y_lower)*(query_x - x_lower)/(x_upper - x_lower)
            end if
        end do
    end function linear_interpolate

end module river_inertial
