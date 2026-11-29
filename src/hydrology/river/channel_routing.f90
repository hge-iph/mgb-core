module river_channel_routing

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    use river_muskingum_cunge, only: &
        & calculate_muskingum_cunge_parameters, &
        & initialize_muskingum_cunge_routing, &
        & route_muskingum_cunge_network
    use river_local_inertial, only: &
        & prepare_inertial_routing, &
        & initialize_inertial_routing, &
        & calculate_inertial_timestep, &
        & calculate_inertial_discharge, &
        & update_inertial_continuity
    implicit none
    private
    public :: prepare_routing
    public :: initialize_routing
    public :: route_muskingum_cunge_network
    public :: calculate_inertial_timestep
    public :: calculate_inertial_discharge
    public :: update_inertial_continuity

contains

    subroutine prepare_routing( &
        & settings, &
        & basin, &
        & channels, &
        & river_coefficients)
        use configuration_types, only: &
            & run_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & river_parameters
        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(inout) :: river_coefficients

        ! Reference discharge from Muskingum preparation also initializes the inertial method.
        call calculate_muskingum_cunge_parameters( &
            & settings, &
            & basin, &
            & channels, &
            & river_coefficients)
        if (river_coefficients%routing_method(1) == 1) then
            call prepare_inertial_routing( &
                & basin, &
                & channels, &
                & river_coefficients)
        end if
    end subroutine prepare_routing

    subroutine initialize_routing( &
        & basin, &
        & channels, &
        & river_coefficients, &
        & boundaries, &
        & exchange, &
        & hydraulics, &
        & diagnostics)
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & river_parameters, &
            & river_boundaries, &
            & land_river_exchange, &
            & river_state
        use diagnostics_types, only: &
            & water_diagnostics
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(in) :: river_coefficients
        type(river_boundaries), intent(in) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(water_diagnostics), intent(inout) :: diagnostics

        call initialize_muskingum_cunge_routing( &
            & basin, &
            & river_coefficients, &
            & boundaries, &
            & exchange, &
            & hydraulics)
        if (river_coefficients%inertial_catchment_count > 0) then
            call initialize_inertial_routing( &
                & basin, &
                & channels, &
                & river_coefficients, &
                & hydraulics, &
                & diagnostics)
        end if
    end subroutine initialize_routing

end module river_channel_routing
