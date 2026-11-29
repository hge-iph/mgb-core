module river_local_inertial

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: prepare_inertial_routing, initialize_inertial_routing
    public :: calculate_inertial_timestep, calculate_inertial_discharge, update_inertial_continuity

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

        associate ( &
            & route_downstream => river_coefficients%routing_downstream_catchment, &
            & downstream => basin%downstream_catchment)

            call build_flood_topology( &
                & basin, &
                & river_coefficients)
            call build_floodplain_tables( &
                & basin, &
                & channels, &
                & river_coefficients)
            route_downstream = downstream
        end associate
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

        integer(int32) :: i_catch      ! catchment index [1]
        integer(int32) :: i_down       ! downstream-catchment index [1]
        integer(int32) :: i_up_slot    ! upstream-topology slot index [1]

        associate ( &
            & upstream => river_coefficients%upstream_topology, &
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & downstream => basin%downstream_catchment)

            upstream = 0

            do i_catch = 1, n_catch
                i_down = downstream(i_catch)
                !Identifying the downstream catchment of i_catch
                if (i_down < 0) cycle
                !This catchment is a outlet
                upstream(i_down, 1) = upstream(i_down, 1) + 1
                i_up_slot = upstream(i_down, 1)
                upstream(i_down, 1 + i_up_slot) = i_catch
            end do
        end associate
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

        integer(int32) :: i_catch             ! catchment index [1]
        integer(int32) :: i_point             ! floodplain-point index [1]
        real(real64) :: dz                    ! elevation increment [m]
        real(real64) :: dv                    ! volume increment [m3]
        real(real64) :: a_prev                ! preceding floodplain area [km2]
        real(real64) :: a_curr                ! current floodplain area [km2]
        real(real64) :: first_level_volume    ! first floodplain volume increment [m3]
        real(real64) :: first_level_depth     ! first floodplain elevation interval [m]

        associate ( &
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & z_table => river_coefficients%stage_table, &     ! stage table [m]
            & v_table => river_coefficients%volume_table, &    ! volume table [m3]
            & a_table => river_coefficients%area_table, &      ! area table [km2]
            & z_bed => channels%floodplain_bottom_elevation, &    ! floodplain bottom elevation [m]
            & h_bank => channels%bankfull_depth, &                ! bankfull depth [m]
            & b_chan => channels%river_width, &                   ! river width [m]
            & l_chan => channels%river_length, &                  ! river length [km]
            & z_flood => channels%floodplain_elevation, &         ! floodplain elevation [m]
            & a_flood_table => channels%floodplain_area, &        ! floodplain area [km2]
            & n_flood => channels%floodplain_point_count)         ! floodplain point count [1]

            do i_catch = 1, n_catch

                ! The first three points describe the channel and first floodplain level.
                z_table(1, i_catch) = z_bed(i_catch) - h_bank(i_catch)
                v_table(1, i_catch) = 0.0
                a_table(1, i_catch) = real(b_chan(i_catch), real64)*real(l_chan(i_catch), real64)/1000.0
                z_table(2, i_catch) = z_bed(i_catch)
                v_table(2, i_catch) = dble(b_chan(i_catch))*h_bank(i_catch)*dble(l_chan(i_catch))*1000.0
                a_table(2, i_catch) = a_table(1, i_catch)
                z_table(3, i_catch) = z_flood(1, i_catch)
                a_table(3, i_catch) = max(a_table(2, i_catch), a_flood_table(1, i_catch))

                first_level_depth = z_table(3, i_catch) - z_table(2, i_catch)
                first_level_volume = 0.5*(a_flood_table(1, i_catch) + 0.0)*first_level_depth*1000000.0
                v_table(3, i_catch) = v_table(2, i_catch) + first_level_volume

                ! Integrate later levels with the trapezoidal rule.
                do i_point = 1, n_flood(i_catch) - 1
                    z_table(i_point + 3, i_catch) = z_flood(i_point + 1, i_catch)
                    a_table(i_point + 3, i_catch) = a_flood_table(i_point + 1, i_catch)
                    dz = z_flood(i_point + 1, i_catch) - z_flood(i_point, i_catch)
                    a_prev = a_flood_table(i_point, i_catch)
                    a_curr = a_flood_table(i_point + 1, i_catch)
                    dv = dz*1000000.0*((a_prev + a_curr)*0.5)
                    v_table(i_point + 3, i_catch) = v_table(i_point + 2, i_catch) + dv
                end do

            end do
        end associate
    end subroutine build_floodplain_tables

    subroutine initialize_inertial_routing( &
        & basin, &
        & channels, &
        & river_coefficients, &
        & hydraulics, &
        & diagnostics)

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

        integer(int32) :: i_catch     ! catchment index [1]
        integer(int32) :: n_points    ! stage-area table point count [1]
        real(real64) :: c_r           ! hydraulic rating-curve scale [m^0.2 s^0.6]
        real(real64) :: e_r           ! hydraulic rating-curve exponent [1]
        real(real64) :: q             ! routed river discharge [m3/s]
        real(real64) :: v             ! river-water volume [m3]
        real(real64) :: a             ! flooded area [km2]
        associate ( &
            & q_neighbor => hydraulics%neighbor_q, &                 ! neighbor discharge [m3/s]
            & q_river => hydraulics%inertial_q, &                    ! inertial discharge [m3/s]
            & q_face => hydraulics%face_q, &                         ! face discharge [m3/s]
            & h_river => hydraulics%water_depth, &                   ! water depth [m]
            & z_surface => hydraulics%water_surface_elevation, &     ! water surface elevation [m]
            & v_river_prev => hydraulics%previous_water_volume, &    ! previous water volume [m3]
            & v_river => hydraulics%current_water_volume, &          ! current water volume [m3]
            & a_flood => hydraulics%current_flooded_area, &          ! current flooded area [km2]
            & i_stage => hydraulics%stage_table_index, &
            & w_grace => diagnostics%grace_total_water_storage, &
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & a_catch => basin%catchment_area, &     ! catchment area [km2]
            & n_chan => channels%n_manning, &                  ! Manning roughness [s/m^(1/3)]
            & b_chan => channels%river_width, &                ! river width [m]
            & s_chan => channels%river_slope, &
            & n_flood => channels%floodplain_point_count, &    ! floodplain point count [1]
            & l_chan => channels%river_length, &               ! river length [km]
            & q_ref => river_coefficients%reference_q, &       ! reference discharge [m3/s]
            & z_table => river_coefficients%stage_table, &     ! stage table [m]
            & v_table => river_coefficients%volume_table, &    ! volume table [m3]
            & a_table => river_coefficients%area_table)        ! area table [km2]

            q_neighbor = 0.0
            w_grace = 0.0

            do i_catch = 1, n_catch

                c_r = (n_chan(i_catch)*(real(b_chan(i_catch), real64)**(2.0/3.0)))**0.6/((s_chan(i_catch)**0.5)**0.6)
                e_r = 0.6
                q = q_ref(i_catch)
                n_points = n_flood(i_catch) + 2
                q_river(i_catch) = q
                q_face = q_ref(i_catch)
                h_river(i_catch) = c_r*(q**e_r)/real(b_chan(i_catch), real64) + 0.00001
                z_surface(i_catch) = z_table(1, i_catch) + h_river(i_catch)
                v_river_prev(i_catch) = h_river(i_catch)*real(b_chan(i_catch), real64)*(l_chan(i_catch)*1000.)
                v = v_river_prev(i_catch)
                a = linear_interpolate(v_table(:, i_catch), a_table(:, i_catch), n_points, v)
                v_river(i_catch) = v
                a_flood(i_catch) = max(a, a_catch(i_catch))
                i_stage(i_catch) = 1

            end do
        end associate
    end subroutine initialize_inertial_routing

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

        real(real64), intent(out) :: dt_route    ! selected inertial timestep [s]
        integer(int32) :: i_catch                ! catchment index [1]
        integer(int32) :: i_sub                  ! subbasin index [1]
        real(real64) :: h_max                    ! flow depth used by the CFL condition [m]
        real(real64) :: dt_min                   ! minimum timestep bound [s]
        real(real64) :: dt_cand                  ! candidate inertial timestep [s]
        real(real64) :: dt_cfl                   ! CFL timestep candidate [s]
        real(real64) :: dt_max                   ! maximum timestep bound [s]

        associate ( &
            & dt_model => settings%model_timestep, &    ! model timestep [s]
            & sub_first => settings%first_subbasin, &
            & sub_last => settings%last_subbasin, &
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & sub_of_catch => basin%catchment_subbasin, &
            & h_river => hydraulics%water_depth, &    ! water depth [m]
            & alpha_cfl => routing_settings%courant_alpha, &    ! courant alpha [1]
            & l_chan => channels%river_length)    ! river length [km]

            dt_cand = real(dt_model, real64)

            do i_catch = 1, n_catch
                !Catchment loop

                i_sub = sub_of_catch(i_catch)
                if ((i_sub < sub_first) .or. (i_sub > sub_last)) cycle
                ! Manual controls for specialized calibration

                ! MAX H to calculates the time-step of Inertial model:
                h_max = (h_river(i_catch))
                ! Correct if equal to zero:
                h_max = max(h_max, 0.001)
                ! Compute time interval:
                dt_cfl = alpha_cfl*l_chan(i_catch)*1000./(gravity*h_max)**0.5
                if (dt_cfl < dt_cand) dt_cand = dt_cfl
            end do

            ! Do not exceed the main model timestep.
            dt_max = real(dt_model, real64)
            dt_min = dt_cand
            dt_route = min(dt_max, dt_min)
        end associate
    end subroutine calculate_inertial_timestep

    subroutine calculate_inertial_discharge( &
        & settings, &
        & basin, &
        & channels, &
        & routing_settings, &
        & river_coefficients, &
        & hydraulics, &
        & reservoirs, &
        & dt_route)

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
        use river_types, only: &
            & reservoir_boundary

        implicit none

        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(in) :: river_coefficients
        type(river_state), intent(inout) :: hydraulics
        type(reservoir_boundary), intent(in) :: reservoirs

        real(real64), intent(in) :: dt_route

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

        integer(int32) :: i_catch        ! catchment index [1]
        integer(int32) :: i_sub          ! subbasin index [1]
        integer(int32) :: i_down         ! downstream-catchment index [1]
        integer(int32) :: i_face         ! lateral-face index [1]
        integer(int32) :: i_face_up      ! first face-catchment index [1]
        integer(int32) :: i_face_down    ! second face-catchment index [1]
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

        associate ( &
            & b_overland => routing_settings%overland_flow_width, &             ! overland flow width [m]
            & n_overland => routing_settings%overland_manning_n, &              ! overland manning n [s/m^(1/3)]
            & s_outlet => routing_settings%downstream_water_surface_slope, &    ! downstream water surface slope [1]
            & use_2d => routing_settings%pseudo_2d_enabled, &
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & sub_of_catch => basin%catchment_subbasin, &
            & sub_first => settings%first_subbasin, &
            & sub_last => settings%last_subbasin, &
            & z_table => river_coefficients%stage_table, &    ! stage table [m]
            & route_downstream => river_coefficients%routing_downstream_catchment, &
            & h_river => hydraulics%water_depth, &         ! water depth [m]
            & q_river => hydraulics%inertial_q, &          ! inertial discharge [m3/s]
            & q_out => hydraulics%outgoing_q_current, &    ! outgoing discharge current [m3/s]
            & u_river => hydraulics%flow_velocity, &       ! flow velocity [m/s]
            & q_neighbor => hydraulics%neighbor_q, &       ! neighbor discharge [m3/s]
            & q_face => hydraulics%face_q, &               ! face discharge [m3/s]
            & l_chan => channels%river_length, &      ! river length [km]
            & h_bank => channels%bankfull_depth, &    ! bankfull depth [m]
            & b_chan => channels%river_width, &       ! river width [m]
            & n_chan => channels%n_manning, &         ! Manning roughness [s/m^(1/3)]
            & n_face_all => channels%face_count, &    ! face count [1]
            & face_up => channels%face_catchment_1, &
            & face_down => channels%face_catchment_2, &
            & dx_face => channels%face_distance, &    ! face distance [m]
            & use_release => reservoirs%release_active, &
            & q_release => reservoirs%requested_release)    ! requested release [m3/s]

            b_face = b_overland
            n_face = n_overland
            !Start catchment loop
            !$omp parallel num_threads(routing_settings%thread_count)

            !$omp do &
            !$omp& private(i_sub,y_up,y_down,z_up,z_down,i_down,h_flow,dx,b_flow,n_flow,q_width_prev,s_flow,q, &
            !$omp& q_numerator,q_denominator)
            do i_catch = 1, n_catch

                ! Manual controls for specialized calibration
                i_sub = sub_of_catch(i_catch)
                if ((i_sub < sub_first) .or. (i_sub > sub_last)) cycle

                ! Bottom level and water level of i_catch catchment:
                z_up = z_table(1, i_catch)
                y_up = h_river(i_catch) + z_up

                ! Bottom level and water level of downstream i_catch catchment:
                i_down = route_downstream(i_catch)
                ! SIN_RESERV

                ! Negative indices mark a basin outlet (-1) or reservoir dam (-2).
                if (i_down < 0) then
                    ! SIN_RESERV

                    ! Reservoir-dam boundaries use a fixed 0.1 m/km fall.
                    if (i_down == -2) then
                        ! SIN_RESERV
                        z_down = z_up - 0.0001*real(l_chan(i_catch)*1000., real64)
                        ! SIN_RESERV (0.1 m/km)
                        y_down = y_up - 0.0001*real(l_chan(i_catch)*1000., real64)
                        ! SIN_RESERV (0.1 m/km)
                    elseif (s_outlet <= 0.000000000001) then
                        ! If slope = 0.00, water is reaching Oceans/Endorreic Lakes -> Fixed level
                        ! condition !
                        z_down = z_up
                        y_down = real(h_bank(i_catch), real64) + z_down
                    else
                        ! Use the configured downstream boundary condition.
                        z_down = z_up - s_outlet*real(l_chan(i_catch)*1000., real64)
                        y_down = y_up - s_outlet*real(l_chan(i_catch)*1000., real64)
                    end if

                else
                    !Computes downstream water elevation
                    z_down = z_table(1, i_down)
                    y_down = h_river(i_down) + z_down
                end if

                ! Calculates the h_flow variable:
                h_flow = max(y_down, y_up) - max(z_down, z_up)
                h_flow = max(h_flow, 0.0)

                if (i_down /= -1) then
                    dx = real(l_chan(i_catch)*1000., real64) + real(l_chan(i_down)*1000., real64)
                    dx = dx/2.
                    !River width
                    b_flow = real(b_chan(i_catch), real64) + real(b_chan(i_down), real64)
                    b_flow = b_flow/2.
                else

                    !Considering the upstream length
                    dx = real(l_chan(i_catch)*1000., real64)
                    b_flow = real(b_chan(i_catch), real64)
                end if

                !River manning coefficient
                n_flow = n_chan(i_catch)

                ! Flow in the last time-step
                q_width_prev = q_river(i_catch)/b_flow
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

                else
                    q = 0.0
                end if

                if (use_release(i_catch)) q = q_release(i_catch)

                ! Updates variable flow inertial:
                q_river(i_catch) = q
                ! in m3/s
                q_out(i_catch) = q_river(i_catch)
                ! in m3/s
                u_river(i_catch) = real(q/(b_flow*h_flow), real32)
                !Flow velocity
            end do
            !$omp end do
            !$omp end parallel

            ! Route lateral flow through pseudo-two-dimensional face connections.
            if (use_2d == 1) then
                !turn on lateral connections

                !PLEASE, BE CAREFUL CLEARING THESE VARIABLES! (neighbor_q and face_q)
                q_neighbor = 0.0

                ! !$OMP PARALLEL DO NUM_THREADS(thread_count) DEFAULT (SHARED)
                !PRIVATE ()
                do i_face = 1, n_face_all

                    i_face_up = face_up(i_face)
                    i_face_down = face_down(i_face)

                    ! Bed and water-surface elevations for the two connected catchments.
                    z_up = z_table(1, i_face_up)
                    y_up = h_river(i_face_up) + z_up
                    z_down = z_table(1, i_face_down)
                    y_down = h_river(i_face_down) + z_down

                    ! Lateral connections are set for overland flow only. Turn off to use
                    ! bifurcation mode
                    if ((y_down > y_up) .and. &
                        & (h_river(i_face_down) > h_bank(i_face_down))) then
                        !OK Water is passing through lateral connections
                    elseif ((y_up > y_down) .and. &
                        & (h_river(i_face_up) > h_bank(i_face_up))) then
                        !OK Water is passing through lateral connections
                    else
                        cycle
                        !Water is not passing through lateral connections
                    end if

                    ! Flow depth above the higher bed controls the connection.
                    h_flow = max(y_down, y_up) - max(z_down, z_up)
                    ! Prevent a negative flow depth.
                    h_flow = max(h_flow, 0.0)

                    dx = real(dx_face(i_face), real64)

                    ! These values are configured by the routing namelist.

                    ! Discharge per unit width from the preceding inertial timestep.
                    q_width_prev = q_face(i_face)/b_face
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
                    q_face(i_face) = q
                    ! m3/s
                    q_neighbor(i_face_up) = q_neighbor(i_face_up) - q_face(i_face)
                    q_neighbor(i_face_down) = q_neighbor(i_face_down) + q_face(i_face)

                end do
                !    !$OMP END PARALLEL DO
            end if
        end associate
    end subroutine calculate_inertial_discharge

    subroutine update_inertial_continuity( &
        & settings, &
        & basin, &
        & channels, &
        & routing_settings, &
        & river_coefficients, &
        & exchange, &
        & hydraulics, &
        & reservoirs, &
        & diagnostics, &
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
        use river_types, only: &
            & reservoir_boundary
        use diagnostics_types, only: &
            & water_diagnostics

        implicit none

        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(in) :: river_coefficients
        type(land_river_exchange), intent(in) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(reservoir_boundary), intent(in) :: reservoirs
        type(water_diagnostics), intent(inout) :: diagnostics

        real(real64), intent(in) :: dt_route
        real(real64), intent(in) :: dt_elapsed
        real(real64), intent(in) :: dt_remaining

        integer(int32) :: i_catch      ! catchment index [1]
        integer(int32) :: i_sub        ! subbasin index [1]
        integer(int32) :: n_up         ! upstream-catchment count [1]
        real(real64) :: q_up           ! total upstream river discharge [m3/s]
        real(real64) :: q_net          ! net horizontal discharge into river storage [m3/s]
        real(real64) :: y              ! interpolated water-surface elevation [m]
        real(real64) :: a              ! interpolated flooded area [km2]
        real(real64) :: r              ! catchment runoff entering the river [m3/s]
        real(real64) :: q              ! routed river discharge [m3/s]
        real(real64) :: q_neighbor     ! net lateral river discharge [m3/s]
        real(real64) :: p              ! precipitation [mm per model timestep]
        real(real64) :: d_et           ! potential open-water evaporation [mm per model timestep]
        real(real64) :: d_infil        ! floodplain infiltration [mm per model timestep]
        real(real64) :: d_vertical     ! net vertical water-loss depth [mm per model timestep]
        real(real64) :: a_flood        ! flooded area [km2]
        real(real64) :: a_catch        ! catchment area [km2]
        real(real64) :: v_prev         ! previous river-water volume [m3]
        real(real64) :: v              ! updated river-water volume [m3]
        real(real64) :: d_et_output    ! open-water evaporation output depth [mm per model timestep]
        real(real64) :: d_storage      ! river-storage output depth [mm]

        associate ( &
            & w_river_mean => diagnostics%river%surface_water, &    ! surface water [mm]
            & et_mean => diagnostics%et%total, &                    ! total ET [mm/step]
            & et_water_mean => diagnostics%et%open_water, &         ! open-water evaporation [mm/step]
            & w_total => diagnostics%total_water_storage, &         ! total water storage [mm]
            & n_catch => basin%catchment_count, &       ! catchment count [1]
            & sub_of_catch => basin%catchment_subbasin, &
            & a_catch_all => basin%catchment_area, &    ! catchment area [km2]
            & sub_first => settings%first_subbasin, &
            & sub_last => settings%last_subbasin, &
            & dt_model => settings%model_timestep, &    ! model timestep [s]
            & q_lat => exchange%catchment_q_current, &          ! catchment discharge current [m3/s]
            & p_through => exchange%throughfall, &              ! throughfall [mm/step]
            & et_water_pot => exchange%potential_open_water_et, &
            & d_flood => exchange%floodplain_infiltration, &    ! floodplain infiltration [mm/step]
            & q_river => hydraulics%inertial_q, &                    ! inertial discharge [m3/s]
            & q_neighbor_all => hydraulics%neighbor_q, &             ! neighbor discharge [m3/s]
            & a_flood_all => hydraulics%current_flooded_area, &      ! current flooded area [km2]
            & v_river_prev => hydraulics%previous_water_volume, &    ! previous water volume [m3]
            & v_river => hydraulics%current_water_volume, &          ! current water volume [m3]
            & i_stage => hydraulics%stage_table_index, &
            & z_surface => hydraulics%water_surface_elevation, &     ! water surface elevation [m]
            & h_river => hydraulics%water_depth, &                   ! water depth [m]
            & upstream => river_coefficients%upstream_topology, &
            & v_table => river_coefficients%volume_table, &    ! volume table [m3]
            & z_table => river_coefficients%stage_table, &     ! stage table [m]
            & a_table => river_coefficients%area_table, &      ! area table [km2]
            & use_v_limit => reservoirs%storage_limit_active, &
            & v_max => reservoirs%maximum_storage, &
            & n_flood => channels%floodplain_point_count)    ! floodplain point count [1]

            w_river_mean = 0.0

            !$omp parallel num_threads(routing_settings%thread_count)
            !$omp do &
            !$omp& private(i_sub,n_up,r,q,q_up,q_neighbor,q_net,p,d_et,d_infil,d_vertical,a_flood,a_catch,v_prev,v, &
            !$omp& d_et_output,d_storage,a,y)
            do i_catch = 1, n_catch

                i_sub = sub_of_catch(i_catch)
                if ((i_sub < sub_first) .or. (i_sub > sub_last)) cycle
                ! Manual controls for specialized calibration

                r = q_lat(i_catch)
                q = q_river(i_catch)
                q_neighbor = q_neighbor_all(i_catch)
                p = p_through(i_catch)
                d_et = et_water_pot(i_catch)
                d_infil = d_flood(i_catch)
                a_flood = a_flood_all(i_catch)
                a_catch = a_catch_all(i_catch)
                v_prev = v_river_prev(i_catch)

                !Number of upstream catchments of i_catch
                n_up = upstream(i_catch, 1)

                !Sum of downstream i_catch flows
                if (upstream(i_catch, 1) == 0) then
                    q_up = 0.0
                else
                    q_up = sum(q_river(upstream(i_catch, 2:1 + n_up)))
                end if

                !to use lateral connections
                d_vertical = d_et + d_infil - p
                q_net = q_up + r - q + q_neighbor
                v = v_prev + dt_route*q_net - d_vertical*dt_route*a_flood*1000000.0/(dt_model*1000.)
                v = max(v, 0.0)
                v_river(i_catch) = v

                if (use_v_limit(i_catch)) then
                    v_river(i_catch) = min(v_river(i_catch), v_max(i_catch))
                end if

                !!Added to include evaporation of open waters from floodplain dynamics
                d_et_output = ((d_et*dt_route*a_flood*1000000.0/(dt_model*1000.))/(a_catch*1000))
                et_mean(i_catch) = et_mean(i_catch) + d_et_output
                ! mm per model timestep
                et_water_mean(i_catch) = et_water_mean(i_catch) + d_et_output
                ! mm per model timestep

                !Interpolates the Area and Level from Volume
                call interpolate_stage_area( &
                    & v_river, &
                    & v_table, &
                    & i_stage, &
                    & i_catch, &
                    & z_table, &
                    & a_table, &
                    & n_flood, &
                    & n_catch, &
                    & y, &
                    & a)

                a_flood_all(i_catch) = min(a, a_catch_all(i_catch))

                !Updates variables:
                z_surface(i_catch) = max(y, z_table(1, i_catch) + 0.001)

                !Calculates depth
                h_river(i_catch) = z_surface(i_catch) - z_table(1, i_catch)

                !Updates the volume
                v_river_prev(i_catch) = v_river(i_catch)

                if (dt_elapsed/dt_remaining == 1) then

                    !Update Terrestrial Water Storage at the end of inertial loop
                    d_storage = real(v_river(i_catch)/real(a_catch*1000.0, real64), real32)
                    w_total(i_catch) = w_total(i_catch) + d_storage
                    w_river_mean(i_catch) = w_river_mean(i_catch) + d_storage

                end if

            end do
            !$omp end do
            !$omp end parallel
        end associate
    end subroutine update_inertial_continuity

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

        integer(int32), intent(in) :: i_catch                ! catchment index [1]
        integer(int32), intent(in) :: n_catch                ! catchment table count [1]
        integer(int32), intent(in) :: n_pts(n_catch)         ! stage-table point count [1]
        integer(int32), intent(inout) :: j_stage(n_catch)    ! current stage-table index [1]
        real(real64), intent(in) :: v(n_catch)               ! current water volume [m3]
        real(real64), intent(in) :: vt(102, n_catch)         ! tabulated water volume [m3]
        real(real64), intent(in) :: st(102, n_catch)         ! tabulated stage [m]
        real(real64), intent(in) :: at(102, n_catch)         ! tabulated flooded area [km2]
        real(real64), intent(out) :: y                       ! interpolated stage [m]
        real(real64), intent(out) :: a                       ! interpolated flooded area [km2]
        real(real64) :: f                                    ! interpolation fraction [1]
        real(real64) :: dv                                   ! tabulated volume interval [m3]
        real(real64) :: v_excess                             ! volume above the tabulated range [m3]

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

end module river_local_inertial
