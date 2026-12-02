module river_channel_routing

    use, intrinsic :: iso_fortran_env, only: int32, real64
    use river_muskingum_cunge, only: &
        & calculate_muskingum_cunge_parameters, &
        & validate_muskingum_boundaries, &
        & initialize_muskingum_cunge_routing, &
        & route_muskingum_cunge_network
    use river_local_inertial, only: &
        & update_routing_geometry => restore_inertial_geometry, &
        & prepare_inertial_routing, &
        & initialize_inertial_routing, &
        & calculate_inertial_timestep, &
        & calculate_inertial_discharge, &
        & update_inertial_continuity
    use river_prescribed_boundary, only: &
        & evaluate_boundary_conditions
    use river_local_inertial, only: &
        & prepare_routing_interval => prepare_inertial_interval, &
        & constrain_routing_timestep => constrain_inertial_timestep, &
        & propose_routing_transfers => propose_inertial_transfers, &
        & accept_routing_transfers => accept_inertial_transfers
    implicit none
    private
    public :: evaluate_boundary_conditions
    public :: prepare_routing_interval, constrain_routing_timestep, propose_routing_transfers, accept_routing_transfers
    public :: prepare_routing, update_routing_geometry
    public :: validate_routing_boundaries
    public :: initialize_routing
    public :: uses_hydraulic_substeps
    public :: advance_network_routing
    public :: compute_hydraulic_timestep
    public :: advance_hydraulic_discharge
    public :: advance_hydraulic_continuity

contains

    subroutine prepare_routing( &
        & settings, &
        & basin, &
        & channels, &
        & river_coefficients, &
        & routing_settings)
        use configuration_types, only: &
            & run_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & routing_options, &
            & river_parameters
        type(routing_options), intent(in) :: routing_settings
        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(inout) :: river_coefficients

        river_coefficients%routing_downstream_catchment = basin%downstream_catchment

        ! Reference discharge from Muskingum preparation also initializes the inertial method.
        associate ( &
            & river_method => river_coefficients%routing_method)

            call calculate_muskingum_cunge_parameters( &
                & settings, &
                & basin, &
                & channels, &
                & river_coefficients, &
                & routing_settings)
            if (river_method(1) == 1) then
                call prepare_inertial_routing( &
                    & basin, &
                    & channels, &
                    & river_coefficients)
            end if
        end associate
    end subroutine prepare_routing

    subroutine validate_routing_boundaries( &
        & coefficients, &
        & data)
        use river_types, only: &
            & river_parameters, &
            & boundary_data
        type(river_parameters), intent(in) :: coefficients
        type(boundary_data), intent(in) :: data
        integer :: index
        integer :: method
        if (.not. data%enabled) return
        do index = 1,size(data%definitions)
            method = coefficients%routing_method(data%definitions(index)%catchment)
            if (method /= 0 .and. method /= 1) error stop 'Unsupported boundary routing method'
        end do
        call validate_muskingum_boundaries( &
            & coefficients, &
            & data)
    end subroutine validate_routing_boundaries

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

        associate ( &
            & n_inertial => river_coefficients%inertial_catchment_count)    ! inertial catchment count [1]

            call validate_routing_boundaries( &
                & river_coefficients, &
                & boundaries%prescribed)
            call initialize_muskingum_cunge_routing( &
                & basin, &
                & river_coefficients, &
                & boundaries, &
                & exchange, &
                & hydraulics)
            if (n_inertial > 0) then
                call initialize_inertial_routing( &
                    & basin, &
                    & channels, &
                    & river_coefficients, &
                    & hydraulics, &
                    & diagnostics)
            end if
        end associate
    end subroutine initialize_routing

    pure logical function uses_hydraulic_substeps( &
        & river_coefficients)
        use river_types, only: &
            & river_parameters
        type(river_parameters), intent(in) :: river_coefficients

        associate ( &
            & n_inertial => river_coefficients%inertial_catchment_count)    ! inertial catchment count [1]

            uses_hydraulic_substeps = n_inertial > 0
        end associate
    end function uses_hydraulic_substeps

    subroutine advance_network_routing( &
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

        ! The network schedule runs before the coordinator refreshes lateral history.
        associate ( &
            & river_method => river_coefficients%routing_method)

            if (river_method(1) /= 0) return
            call route_muskingum_cunge_network( &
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
        end associate
    end subroutine advance_network_routing

    subroutine compute_hydraulic_timestep( &
        & settings, &
        & basin, &
        & channels, &
        & routing_settings, &
        & hydraulics, &
        & dt_route)
        use configuration_types, only: &
            & run_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & routing_options, &
            & river_state

        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(routing_options), intent(in) :: routing_settings
        type(river_state), intent(in) :: hydraulics
        real(real64), intent(out) :: dt_route

        call calculate_inertial_timestep( &
            & settings, &
            & basin, &
            & channels, &
            & routing_settings, &
            & hydraulics, &
            & dt_route)
    end subroutine compute_hydraulic_timestep

    subroutine advance_hydraulic_discharge( &
        & settings, &
        & basin, &
        & channels, &
        & routing_settings, &
        & river_coefficients, &
        & hydraulics, &
        & conditions, &
        & dt_route, &
        & wind_source)
        use configuration_types, only: &
            & run_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & routing_options, &
            & river_parameters, &
            & river_state
        use river_types, only: &
            & river_boundary_conditions

        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(in) :: river_coefficients
        type(river_state), intent(inout) :: hydraulics
        type(river_boundary_conditions), intent(in) :: conditions
        real(real64), intent(in) :: dt_route
        real(real64), intent(in), optional :: wind_source(:)

        call calculate_inertial_discharge( &
            & settings, &
            & basin, &
            & channels, &
            & routing_settings, &
            & river_coefficients, &
            & hydraulics, &
            & conditions, &
            & dt_route, &
            & wind_source)
    end subroutine advance_hydraulic_discharge

    subroutine advance_hydraulic_continuity( &
        & settings, &
        & basin, &
        & channels, &
        & routing_settings, &
        & river_coefficients, &
        & exchange, &
        & hydraulics, &
        & conditions, &
        & diagnostics, &
        & dt_route, &
        & dt_elapsed, &
        & dt_remaining)
        use configuration_types, only: &
            & run_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & routing_options, &
            & river_parameters, &
            & land_river_exchange, &
            & river_state, &
            & river_boundary_conditions
        use diagnostics_types, only: &
            & water_diagnostics

        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(in) :: river_coefficients
        type(land_river_exchange), intent(in) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(river_boundary_conditions), intent(in) :: conditions
        type(water_diagnostics), intent(inout) :: diagnostics
        real(real64), intent(in) :: dt_route
        real(real64), intent(in) :: dt_elapsed
        real(real64), intent(in) :: dt_remaining

        call update_inertial_continuity( &
            & settings, &
            & basin, &
            & channels, &
            & routing_settings, &
            & river_coefficients, &
            & exchange, &
            & hydraulics, &
            & conditions, &
            & diagnostics, &
            & dt_route, &
            & dt_elapsed, &
            & dt_remaining)
    end subroutine advance_hydraulic_continuity

end module river_channel_routing
