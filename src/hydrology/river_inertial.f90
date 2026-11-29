module river_inertial

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: prepare_inertial_routing, initialize_inertial_routing, route_inertial_flow

contains

    subroutine prepare_inertial_routing( &
        & basin, &
        & channels, &
        & river_coefficients)

        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & river_parameters

        implicit none

        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(inout) :: river_coefficients

        call build_flood_topology( &
            & basin, &
            & river_coefficients)
        call build_floodplain_tables( &
            & basin, &
            & channels, &
            & river_coefficients)
        river_coefficients%routing_downstream_catchment = basin%downstream_catchment
    end subroutine prepare_inertial_routing

    subroutine build_flood_topology( &
        & basin, &
        & river_coefficients)

        use geometry_types, only: &
            & catchment_geometry
        use river_types, only: &
            & river_parameters

        implicit none

        type(catchment_geometry), intent(in) :: basin
        type(river_parameters), intent(inout) :: river_coefficients

        ! Symbols:
        ! i_catch   catchment index [1]
        ! i_down    downstream-catchment index [1]
        ! i_up_slot upstream-topology slot index [1]
        integer(int32) :: i_catch
        integer(int32) :: i_down
        integer(int32) :: i_up_slot

        river_coefficients%upstream_topology = 0

        do i_catch = 1, basin%catchment_count
            i_down = basin%downstream_catchment(i_catch)
            !Identifying the downstream catchment of i_catch
            if (i_down < 0) cycle
            !This catchment is a outlet
            river_coefficients%upstream_topology(i_down, 1) = river_coefficients%upstream_topology(i_down, 1) + 1
            i_up_slot = river_coefficients%upstream_topology(i_down, 1)
            river_coefficients%upstream_topology(i_down, 1 + i_up_slot) = i_catch
        end do

        return
    end subroutine build_flood_topology

    subroutine build_floodplain_tables( &
        & basin, &
        & channels, &
        & river_coefficients)

        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & river_parameters

        implicit none

        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(inout) :: river_coefficients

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

        do i_catch = 1, basin%catchment_count

            ! The first three points describe the channel and first floodplain level.
            river_coefficients%stage_table(1, i_catch) = channels%floodplain_bottom_elevation(i_catch) - &
                & channels%bankfull_depth(i_catch)
            river_coefficients%volume_table(1, i_catch) = 0.0
            river_coefficients%area_table(1, i_catch) = real(channels%river_width(i_catch), real64)* &
                & real(channels%river_length(i_catch), real64)/1000.0
            river_coefficients%stage_table(2, i_catch) = channels%floodplain_bottom_elevation(i_catch)
            river_coefficients%volume_table(2, i_catch) = dble(channels%river_width(i_catch))*channels%bankfull_depth(i_catch)* &
                & dble(channels%river_length(i_catch))*1000.0
            river_coefficients%area_table(2, i_catch) = river_coefficients%area_table(1, i_catch)
            river_coefficients%stage_table(3, i_catch) = channels%floodplain_elevation(1, i_catch)
            river_coefficients%area_table(3, i_catch) = max(river_coefficients%area_table(2, i_catch), &
                & channels%floodplain_area(1, i_catch))

            first_level_depth = river_coefficients%stage_table(3, i_catch) - river_coefficients%stage_table(2, i_catch)
            first_level_volume = 0.5*(channels%floodplain_area(1, i_catch) + 0.0)*first_level_depth*1000000.0
            river_coefficients%volume_table(3, i_catch) = river_coefficients%volume_table(2, i_catch) + first_level_volume

            ! Integrate later levels with the trapezoidal rule.
            do i_point = 1, channels%floodplain_point_count(i_catch) - 1
                river_coefficients%stage_table(i_point + 3, i_catch) = channels%floodplain_elevation(i_point + 1, i_catch)
                river_coefficients%area_table(i_point + 3, i_catch) = channels%floodplain_area(i_point + 1, i_catch)
                dz = channels%floodplain_elevation(i_point + 1, i_catch) - channels%floodplain_elevation(i_point, i_catch)
                a_prev = channels%floodplain_area(i_point, i_catch)
                a_curr = channels%floodplain_area(i_point + 1, i_catch)
                dv = dz*1000000.0*((a_prev + a_curr)*0.5)
                river_coefficients%volume_table(i_point + 3, i_catch) = river_coefficients%volume_table(i_point + 2, i_catch) + dv
            end do

        end do

        return
    end subroutine build_floodplain_tables

    subroutine initialize_inertial_routing( &
        & basin, &
        & channels, &
        & river_coefficients, &
        & hydraulics, &
        & diagnostics)
        use interpolation, only: &
            & linear_interpolate

        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & river_parameters, &
            & river_state
        use diagnostics_types, only: &
            & water_diagnostics

        implicit none

        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(in) :: river_coefficients
        type(river_state), intent(inout) :: hydraulics
        type(water_diagnostics), intent(inout) :: diagnostics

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
        hydraulics%neighbor_q = 0.0
        diagnostics%grace_total_water_storage = 0.0

        do i_catch = 1, basin%catchment_count

            c_r = (channels%n_manning(i_catch)*(real(channels%river_width(i_catch), real64)**(2.0/3.0)))**0.6/ &
                & ((channels%river_slope(i_catch)**0.5)**0.6)
            e_r = 0.6
            q = river_coefficients%reference_q(i_catch)
            n_points = channels%floodplain_point_count(i_catch) + 2
            hydraulics%inertial_q(i_catch) = q
            hydraulics%face_q = river_coefficients%reference_q(i_catch)
            hydraulics%water_depth(i_catch) = c_r*(q**e_r)/real(channels%river_width(i_catch), real64) + 0.00001
            hydraulics%water_surface_elevation(i_catch) = river_coefficients%stage_table(1, i_catch) + &
                & hydraulics%water_depth(i_catch)
            hydraulics%previous_water_volume(i_catch) = hydraulics%water_depth(i_catch)*real(channels%river_width(i_catch), &
                & real64)*(channels%river_length(i_catch)*1000.)
            v = hydraulics%previous_water_volume(i_catch)
            a = linear_interpolate(river_coefficients%volume_table(:, i_catch), river_coefficients%area_table(:, i_catch), &
                & n_points, v)
            hydraulics%current_water_volume(i_catch) = v
            hydraulics%current_flooded_area(i_catch) = max(a, basin%catchment_area(i_catch))
            hydraulics%stage_table_index(i_catch) = 1

        end do

    end subroutine

    subroutine route_inertial_flow( &
        & settings, &
        & basin, &
        & channels, &
        & routing_settings, &
        & river_coefficients, &
        & exchange, &
        & hydraulics, &
        & reservoir_inputs, &
        & diagnostics, &
        & outputs, &
        & i_step)

        use configuration_types, only: &
            & run_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & routing_options, &
            & river_parameters, &
            & land_river_exchange, &
            & river_state
        use reservoir_types, only: &
            & reservoir_data
        use diagnostics_types, only: &
            & water_diagnostics, &
            & output_buffers

        implicit none

        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(in) :: river_coefficients
        type(land_river_exchange), intent(in) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(reservoir_data), intent(in) :: reservoir_inputs
        type(water_diagnostics), intent(inout) :: diagnostics
        type(output_buffers), intent(inout) :: outputs

        ! Symbols:
        ! i_step        current model timestep index [1]
        ! dt_route      selected inertial substep [s]
        ! dt_elapsed    elapsed time in the current model step [s]
        ! dt_remaining  model timestep duration [s]
        integer(int32), intent(in) :: i_step
        real(real64) :: dt_elapsed
        real(real64) :: dt_route
        real(real64) :: dt_remaining

        !Initializes aggregating time step loop variable
        dt_elapsed = 0.0
        dt_remaining = real(settings%model_timestep, real64)

        !Intertial Routing loop
        do while (dt_elapsed < dt_remaining)

            call calculate_inertial_timestep( &
                & settings, &
                & basin, &
                & channels, &
                & routing_settings, &
                & hydraulics, &
                & dt_route)

            ! Needed to adjust routing time step at last loop interval (i.e. in order to not exceed
            ! Water balance timestep in seconds.
            dt_route = min(dt_route, dt_remaining - dt_elapsed)

            !Updates the loop variable
            dt_elapsed = dt_elapsed + dt_route

            call calculate_inertial_discharge( &
                & settings, &
                & basin, &
                & channels, &
                & routing_settings, &
                & river_coefficients, &
                & hydraulics, &
                & reservoir_inputs, &
                & i_step, &
                & dt_route, &
                & dt_elapsed, &
                & dt_remaining)
            call update_inertial_continuity( &
                & settings, &
                & basin, &
                & channels, &
                & routing_settings, &
                & river_coefficients, &
                & exchange, &
                & hydraulics, &
                & reservoir_inputs, &
                & diagnostics, &
                & outputs, &
                & i_step, &
                & dt_route, &
                & dt_elapsed, &
                & dt_remaining)

        end do

        return
    end subroutine

    subroutine calculate_inertial_timestep( &
        & settings, &
        & basin, &
        & channels, &
        & routing_settings, &
        & hydraulics, &
        & dt_route)

        use configuration_types, only: &
            & run_settings, &
            & gravity
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & routing_options, &
            & river_state

        implicit none

        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(routing_options), intent(in) :: routing_settings
        type(river_state), intent(in) :: hydraulics

        ! Symbols:
        ! i_catch      catchment index [1]
        ! i_sub        subbasin index [1]
        ! h_max        flow depth used by the CFL condition [m]
        ! dt_route     selected inertial timestep [s]
        ! dt_cand      candidate inertial timestep [s]
        ! dt_min       minimum timestep bound [s]
        ! dt_cfl       CFL timestep candidate [s]
        ! dt_max       maximum timestep bound [s]
        real(real64), intent(out) :: dt_route
        integer(int32) :: i_catch
        integer(int32) :: i_sub
        real(real64) :: h_max
        real(real64) :: dt_min
        real(real64) :: dt_cand
        real(real64) :: dt_cfl
        real(real64) :: dt_max

        dt_cand = real(settings%model_timestep, real64)

        do i_catch = 1, basin%catchment_count
            !Catchment loop

            i_sub = basin%catchment_subbasin(i_catch)
            if ((i_sub < settings%first_subbasin) .or. (i_sub > settings%last_subbasin)) cycle
            ! Manual controls for specialized calibration

            ! MAX H to calculates the time-step of Inertial model:
            h_max = (hydraulics%water_depth(i_catch))
            ! Correct if equal to zero:
            h_max = max(h_max, 0.001)
            ! Compute time interval:
            dt_cfl = routing_settings%courant_alpha*channels%river_length(i_catch)*1000./(gravity*h_max)**0.5
            if (dt_cfl < dt_cand) dt_cand = dt_cfl
        end do

        ! Do not exceed the main model timestep.
        dt_max = real(settings%model_timestep, real64)
        dt_min = dt_cand
        dt_route = min(dt_max, dt_min)

    end subroutine

    subroutine calculate_inertial_discharge( &
        & settings, &
        & basin, &
        & channels, &
        & routing_settings, &
        & river_coefficients, &
        & hydraulics, &
        & reservoir_inputs, &
        & i_step, &
        & dt_route, &
        & dt_elapsed, &
        & dt_remaining)

        use omp_lib

        use configuration_types, only: &
            & run_settings, &
            & gravity
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & routing_options, &
            & river_parameters, &
            & river_state
        use reservoir_types, only: &
            & reservoir_data

        implicit none

        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(in) :: river_coefficients
        type(river_state), intent(inout) :: hydraulics
        type(reservoir_data), intent(in) :: reservoir_inputs

        integer(int32), intent(in) :: i_step
        real(real64), intent(in) :: dt_route
        real(real64), intent(in) :: dt_elapsed
        real(real64), intent(in) :: dt_remaining

        ! Symbols:
        ! i_catch       catchment index [1]
        ! i_sub         subbasin index [1]
        ! i_down        downstream-catchment index [1]
        ! i_face        lateral-face index [1]
        ! i_face_up     first face-catchment index [1]
        ! i_face_down   second face-catchment index [1]
        ! i_res         reservoir index [1]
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
        ! b_face        lateral-face width [m]
        ! n_face        lateral-face Manning roughness [s/m^(1/3)]
        ! q_numerator   inertial-equation momentum numerator [m2/s]
        ! q_denominator inertial-equation friction denominator [1]
        ! q_previous    previous routed river discharge [m3/s]
        ! q_target      prescribed reservoir discharge [m3/s]
        integer(int32) :: i_catch
        integer(int32) :: i_sub
        integer(int32) :: i_down
        integer(int32) :: i_face
        integer(int32) :: i_face_up
        integer(int32) :: i_face_down
        integer(int32) :: i_res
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
        real(real64) :: b_face
        real(real64) :: n_face
        real(real64) :: q_numerator
        real(real64) :: q_denominator
        real(real64) :: q_previous
        real(real64) :: q_target

        b_face = routing_settings%overland_flow_width
        n_face = routing_settings%overland_manning_n
        !Start catchment loop
        !$omp parallel num_threads(routing_settings%thread_count)

        !$omp do &
        !$omp& private(i_sub,y_up,y_down,z_up,z_down,i_down,i_res,h_flow,dx,b_flow,n_flow,q_width_prev,s_flow,q, &
        !$omp& q_numerator,q_denominator,q_previous,q_target)
        do i_catch = 1, basin%catchment_count

            ! Manual controls for specialized calibration
            i_sub = basin%catchment_subbasin(i_catch)
            if ((i_sub < settings%first_subbasin) .or. (i_sub > settings%last_subbasin)) cycle

            ! Bottom level and water level of i_catch catchment:
            z_up = river_coefficients%stage_table(1, i_catch)
            y_up = hydraulics%water_depth(i_catch) + z_up

            ! Bottom level and water level of downstream i_catch catchment:
            i_down = river_coefficients%routing_downstream_catchment(i_catch)
            ! SIN_RESERV

            ! Negative indices mark a basin outlet (-1) or reservoir dam (-2).
            if (i_down < 0) then
                ! SIN_RESERV

                ! Reservoir-dam boundaries use a fixed 0.1 m/km fall.
                if (i_down == -2) then
                    ! SIN_RESERV
                    z_down = z_up - 0.0001*real(channels%river_length(i_catch)*1000., real64)
                    ! SIN_RESERV (0.1 m/km)
                    y_down = y_up - 0.0001*real(channels%river_length(i_catch)*1000., real64)
                    ! SIN_RESERV (0.1 m/km)
                elseif (routing_settings%downstream_water_surface_slope <= 0.000000000001) then
                    ! If slope = 0.00, water is reaching Oceans/Endorreic Lakes -> Fixed level
                    ! condition !
                    z_down = z_up
                    y_down = real(channels%bankfull_depth(i_catch), real64) + z_down
                else
                    ! Use the configured downstream boundary condition.
                    z_down = z_up - routing_settings%downstream_water_surface_slope*real(channels%river_length(i_catch)*1000., &
                        & real64)
                    y_down = y_up - routing_settings%downstream_water_surface_slope*real(channels%river_length(i_catch)*1000., &
                        & real64)
                end if

            else
                !Computes downstream water elevation
                z_down = river_coefficients%stage_table(1, i_down)
                y_down = hydraulics%water_depth(i_down) + z_down
            end if

            ! Calculates the h_flow variable:
            h_flow = max(y_down, y_up) - max(z_down, z_up)
            h_flow = max(h_flow, 0.0)

            if (i_down /= -1) then
                dx = real(channels%river_length(i_catch)*1000., real64) + real(channels%river_length(i_down)*1000., real64)
                dx = dx/2.
                !River width
                b_flow = real(channels%river_width(i_catch), real64) + real(channels%river_width(i_down), real64)
                b_flow = b_flow/2.
            else

                !Considering the upstream length
                dx = real(channels%river_length(i_catch)*1000., real64)
                b_flow = real(channels%river_width(i_catch), real64)
            end if

            !River manning coefficient
            n_flow = channels%n_manning(i_catch)

            ! Flow in the last time-step
            q_width_prev = hydraulics%inertial_q(i_catch)/b_flow
            ! in m2/s

            ! Water table slope:
            s_flow = -(y_up - y_down)/dx

            ! Calculates flow from Inertial equation (m2/s) for each i_catch:
            if (h_flow > 0.0) then
                q_numerator = q_width_prev - gravity*dt_route*h_flow*s_flow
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
                !endif

            else
                q = 0.0
            end if

            !! SIN_RESERV
            i_res = reservoir_inputs%reservoir_index_by_catchment(i_catch)
            if (i_res > 0) then
                if (reservoir_inputs%reservoir_outflow(i_step, i_res) > -0.01) then
                    q_previous = hydraulics%previous_outer_discharge(i_catch)
                    q_target = reservoir_inputs%reservoir_outflow(i_step, i_res)
                    q = q_previous + dt_elapsed/dt_remaining*(q_target - q_previous)
                end if
            end if
            !! SIN_RESERV

            ! Updates variable flow inertial:
            hydraulics%inertial_q(i_catch) = q
            ! in m3/s
            hydraulics%outgoing_q_current(i_catch) = hydraulics%inertial_q(i_catch)
            ! in m3/s
            hydraulics%flow_velocity(i_catch) = real(q/(b_flow*h_flow), real32)
            !Flow velocity
        end do
        !$omp end do
        !$omp end parallel

        ! Route lateral flow through pseudo-two-dimensional face connections.
        if (routing_settings%pseudo_2d_enabled == 1) then
            !turn on lateral connections

            !PLEASE, BE CAREFUL CLEARING THESE VARIABLES! (neighbor_q and face_q)
            hydraulics%neighbor_q = 0.0

            ! !$OMP PARALLEL DO NUM_THREADS(thread_count) DEFAULT (SHARED)
            !PRIVATE ()
            do i_face = 1, channels%face_count

                i_face_up = channels%face_catchment_1(i_face)
                i_face_down = channels%face_catchment_2(i_face)

                ! Bed and water-surface elevations for the two connected catchments.
                z_up = river_coefficients%stage_table(1, i_face_up)
                y_up = hydraulics%water_depth(i_face_up) + z_up
                z_down = river_coefficients%stage_table(1, i_face_down)
                y_down = hydraulics%water_depth(i_face_down) + z_down

                ! Lateral connections are set for overland flow only. Turn off to use
                ! bifurcation mode
                if ((y_down > y_up) .and. &
                    & (hydraulics%water_depth(i_face_down) > channels%bankfull_depth(i_face_down))) then
                    !OK Water is passing through lateral connections
                elseif ((y_up > y_down) .and. &
                    & (hydraulics%water_depth(i_face_up) > channels%bankfull_depth(i_face_up))) then
                    !OK Water is passing through lateral connections
                else
                    cycle
                    !Water is not passing through lateral connections
                end if

                ! Flow depth above the higher bed controls the connection.
                h_flow = max(y_down, y_up) - max(z_down, z_up)
                ! Prevent a negative flow depth.
                h_flow = max(h_flow, 0.0)

                dx = real(channels%face_distance(i_face), real64)

                ! These values are configured by the routing namelist.

                ! Discharge per unit width from the preceding inertial timestep.
                q_width_prev = hydraulics%face_q(i_face)/b_face
                ! m2/s

                ! Water-surface slope across the connection.
                s_flow = -(y_up - y_down)/dx

                ! Inertial discharge per unit width at the downstream face.
                if (h_flow > 0.0) then
                    q_numerator = q_width_prev - gravity*dt_route*h_flow*s_flow
                    q_denominator = 1.+gravity*dt_route*h_flow*n_face*n_face*abs(q_width_prev)/(h_flow**(10.0/3.0))
                    q = q_numerator/q_denominator
                    q = q*b_face
                else
                    q = 0.0
                end if

                ! Store discharge for the next inertial timestep.
                hydraulics%face_q(i_face) = q
                ! m3/s
                hydraulics%neighbor_q(i_face_up) = hydraulics%neighbor_q(i_face_up) - hydraulics%face_q(i_face)
                hydraulics%neighbor_q(i_face_down) = hydraulics%neighbor_q(i_face_down) + hydraulics%face_q(i_face)

            end do
            !    !$OMP END PARALLEL DO
        end if

    end subroutine calculate_inertial_discharge

    subroutine update_inertial_continuity( &
        & settings, &
        & basin, &
        & channels, &
        & routing_settings, &
        & river_coefficients, &
        & exchange, &
        & hydraulics, &
        & reservoir_inputs, &
        & diagnostics, &
        & outputs, &
        & i_step, &
        & dt_route, &
        & dt_elapsed, &
        & dt_remaining)

        use omp_lib

        use configuration_types, only: &
            & run_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & routing_options, &
            & river_parameters, &
            & land_river_exchange, &
            & river_state
        use reservoir_types, only: &
            & reservoir_data
        use diagnostics_types, only: &
            & water_diagnostics, &
            & output_buffers

        implicit none

        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(in) :: river_coefficients
        type(land_river_exchange), intent(in) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(reservoir_data), intent(in) :: reservoir_inputs
        type(water_diagnostics), intent(inout) :: diagnostics
        type(output_buffers), intent(inout) :: outputs

        integer(int32), intent(in) :: i_step
        real(real64), intent(in) :: dt_route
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

        outputs%surface_water_output = 0.0

        !$omp parallel num_threads(routing_settings%thread_count)
        !$omp do &
        !$omp& private(i_sub,n_up,r,q,q_up,q_neighbor,q_net,p,d_et,d_infil,d_vertical,a_flood,a_catch,v_prev,v, &
        !$omp& d_et_output,d_storage,a,y)
        do i_catch = 1, basin%catchment_count

            i_sub = basin%catchment_subbasin(i_catch)
            if ((i_sub < settings%first_subbasin) .or. (i_sub > settings%last_subbasin)) cycle
            ! Manual controls for specialized calibration

            r = exchange%catchment_q_current(i_catch)
            q = hydraulics%inertial_q(i_catch)
            q_neighbor = hydraulics%neighbor_q(i_catch)
            p = exchange%throughfall(i_catch)
            d_et = exchange%potential_open_water_et(i_catch)
            d_infil = exchange%floodplain_infiltration(i_catch)
            a_flood = hydraulics%current_flooded_area(i_catch)
            a_catch = basin%catchment_area(i_catch)
            v_prev = hydraulics%previous_water_volume(i_catch)

            !Number of upstream catchments of i_catch
            n_up = river_coefficients%upstream_topology(i_catch, 1)

            !Sum of downstream i_catch flows
            if (river_coefficients%upstream_topology(i_catch, 1) == 0) then
                q_up = 0.0
            else
                q_up = sum(hydraulics%inertial_q(river_coefficients%upstream_topology(i_catch, 2:1 + n_up)))
            end if

            !to use lateral connections
            d_vertical = d_et + d_infil - p
            q_net = q_up + r - q + q_neighbor
            v = v_prev + dt_route*q_net - d_vertical*dt_route*a_flood*1000000.0/(settings%model_timestep*1000.)
            v = max(v, 0.0)
            hydraulics%current_water_volume(i_catch) = v

            !! SIN_RESERV
            if (reservoir_inputs%reservoir_index_by_catchment(i_catch) > 0 .and. &
                & reservoir_inputs%reservoir_start_timestep(i_catch) <= i_step) then
                hydraulics%current_water_volume(i_catch) = min(hydraulics%current_water_volume(i_catch), &
                    & river_coefficients%volume_table(2, i_catch))
                ! max vol calha cheia
            end if
            !! SIN_RESERV

            !!Added to include evaporation of open waters from floodplain dynamics
            d_et_output = ((d_et*dt_route*a_flood*1000000.0/(settings%model_timestep*1000.))/(a_catch*1000))
            outputs%et_output(i_catch) = outputs%et_output(i_catch) + d_et_output
            ! mm per model timestep
            outputs%open_water_et_output(i_catch) = outputs%open_water_et_output(i_catch) + d_et_output
            ! mm per model timestep

            !Interpolates the Area and Level from Volume
            call interpolate_stage_area( &
                & hydraulics%current_water_volume, &
                & river_coefficients%volume_table, &
                & hydraulics%stage_table_index, &
                & i_catch, &
                & river_coefficients%stage_table, &
                & river_coefficients%area_table, &
                & channels%floodplain_point_count, &
                & basin%catchment_count, &
                & y, &
                & a)

            hydraulics%current_flooded_area(i_catch) = min(a, basin%catchment_area(i_catch))

            !Updates variables:
            hydraulics%water_surface_elevation(i_catch) = max(y, river_coefficients%stage_table(1, i_catch) + 0.001)

            !Calculates depth
            hydraulics%water_depth(i_catch) = hydraulics%water_surface_elevation(i_catch) - river_coefficients%stage_table(1, &
                & i_catch)

            !Updates the volume
            hydraulics%previous_water_volume(i_catch) = hydraulics%current_water_volume(i_catch)

            if (dt_elapsed/dt_remaining == 1) then

                !Update Terrestrial Water Storage at the end of inertial loop
                d_storage = real(hydraulics%current_water_volume(i_catch)/real(a_catch*1000.0, real64), real32)
                diagnostics%total_water_storage(i_catch) = diagnostics%total_water_storage(i_catch) + d_storage
                outputs%surface_water_output(i_catch) = outputs%surface_water_output(i_catch) + d_storage

            end if

        end do
        !$omp end do
        !$omp end parallel

    end subroutine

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

                !Finds the%over the actual index of stage-area-volume table:
                dv = vt(j_stage(i_catch) + 1, i_catch) - vt(j_stage(i_catch), i_catch)
                f = (v(i_catch) - vt(j_stage(i_catch), i_catch))/dv
                !Interpolates values based on%above:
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
                    !Exit subroutine%Vinicius Siqueira, 27/12/2016
                end if

            else
                j_stage(i_catch) = j_stage(i_catch) - 1
            end if

        end do

    end subroutine interpolate_stage_area

end module river_inertial
