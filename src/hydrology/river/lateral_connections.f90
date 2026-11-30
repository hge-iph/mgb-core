module river_lateral_connections

    use, intrinsic :: iso_fortran_env, only: &
        & real64
    use configuration_types, only: &
        & gravity
    use river_extension_types, only: &
        & connection_geometry, &
        & connection_state, &
        & connection_overbank
    implicit none
    private
    public :: compute_connection_discharge
    public :: compute_connection_timestep

contains

    subroutine compute_connection_discharge( &
        & geometry, &
        & bankfull_depth, &
        & water_depth, &
        & water_surface_elevation, &
        & dt_route, &
        & state)
        type(connection_geometry), intent(in) :: geometry
        real(real64), intent(in) :: bankfull_depth(:) ! m
        real(real64), intent(in) :: water_depth(:) ! m
        real(real64), intent(in) :: water_surface_elevation(:) ! m
        real(real64), intent(in) :: dt_route ! s
        type(connection_state), intent(inout) :: state
        integer :: i_face
        integer :: i_from
        integer :: i_to
        integer :: i_donor
        real(real64) :: h_flow ! Hydraulic depth above the connection sill [m].
        real(real64) :: q_width_prev ! Previous accepted discharge per unit width [m2/s].
        real(real64) :: slope ! Water surface slope in the positive connection direction [1].
        real(real64) :: numerator
        real(real64) :: denominator
        real(real64) :: q ! Proposed signed discharge [m3/s].

        if (geometry%count == 0) return
        associate ( &
            & n_faces => geometry%count, &
            & face_from => geometry%from_catchment, &
            & face_to => geometry%to_catchment, &
            & mode => geometry%mode, &
            & width => geometry%width, &
            & distance => geometry%distance, &
            & roughness => geometry%manning_n, &
            & sill => geometry%sill_elevation, &
            & q_face => state%discharge)

            do i_face = 1, n_faces
                i_from = face_from(i_face)
                i_to = face_to(i_face)
                h_flow = max(water_surface_elevation(i_from), water_surface_elevation(i_to)) - sill(i_face)
                q = 0
                if (h_flow > 0) then
                    q_width_prev = q_face(i_face)/width(i_face)
                    slope = (water_surface_elevation(i_to) - water_surface_elevation(i_from))/distance(i_face)
                    numerator = q_width_prev - gravity*dt_route*h_flow*slope
                    denominator = 1 + gravity*dt_route*roughness(i_face)**2*abs(q_width_prev)/h_flow**(7._real64/3)
                    q = width(i_face)*numerator/denominator
                    i_donor = i_from
                    if (q < 0) i_donor = i_to
                    ! Gate the actual donor, including flow that persists against the current surface gradient.
                    if (water_surface_elevation(i_donor) <= sill(i_face)) q = 0
                    if (mode(i_face) == connection_overbank) then
                        if (water_depth(i_donor) <= bankfull_depth(i_donor)) q = 0
                    end if
                end if
                ! The coordinator limits competing channel and lateral transfers together before reuse.
                q_face(i_face) = q
            end do
        end associate
    end subroutine compute_connection_discharge

    subroutine compute_connection_timestep( &
        & geometry, &
        & water_surface_elevation, &
        & courant_alpha, &
        & dt_route)
        type(connection_geometry), intent(in) :: geometry
        real(real64), intent(in) :: water_surface_elevation(:) ! m
        real(real64), intent(in) :: courant_alpha
        real(real64), intent(inout) :: dt_route ! s
        integer :: i_face
        real(real64) :: h_flow ! m
        real(real64) :: dt_cfl ! s

        if (geometry%count == 0) return
        associate ( &
            & n_faces => geometry%count, &
            & face_from => geometry%from_catchment, &
            & face_to => geometry%to_catchment, &
            & distance => geometry%distance, &
            & sill => geometry%sill_elevation)

            do i_face = 1, n_faces
                h_flow = max(water_surface_elevation(face_from(i_face)), water_surface_elevation(face_to(i_face))) - sill(i_face)
                h_flow = max(h_flow, 0.001_real64)
                dt_cfl = courant_alpha*distance(i_face)/sqrt(gravity*h_flow)
                dt_route = min(dt_route, dt_cfl)
            end do
        end associate
    end subroutine compute_connection_timestep

end module river_lateral_connections
