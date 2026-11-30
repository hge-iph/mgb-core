module river_step

    use, intrinsic :: iso_fortran_env, only: &
        & int32, &
        & real32, &
        & real64
    implicit none
    private
    public :: advance_river_system

contains

    subroutine advance_river_system( &
        & settings, &
        & basin, &
        & channels, &
        & routing_settings, &
        & river_coefficients, &
        & boundaries, &
        & exchange, &
        & hydraulics, &
        & diagnostics, &
        & i_step, &
        & wind_speed)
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
            & water_diagnostics
        use river_channel_routing, only: &
            & uses_hydraulic_substeps, &
            & advance_network_routing, &
            & compute_hydraulic_timestep, &
            & advance_hydraulic_discharge, &
            & advance_hydraulic_continuity, &
            & evaluate_boundary_conditions, &
            & compute_wind_source, &
            & compute_connection_discharge, &
            & compute_connection_timestep, &
            & constrain_boundary_timestep, &
            & accept_river_transfers
        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(in) :: river_coefficients
        type(river_boundaries), intent(inout) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(water_diagnostics), intent(inout) :: diagnostics
        integer(int32), intent(in) :: i_step
        real(real32), intent(in), optional :: wind_speed(:)
        integer(int32) :: i_catch
        real(real64) :: dt_route
        real(real64) :: dt_elapsed
        real(real64) :: dt_remaining
        real(real64) :: outer_start
        real(real64) :: start_time
        real(real64) :: wind_source(basin%catchment_count)
        logical :: use_extensions

        call advance_network_routing( &
            & settings, &
            & basin, &
            & channels, &
            & river_coefficients, &
            & boundaries, &
            & exchange, &
            & hydraulics, &
            & diagnostics%river, &
            & i_step)
        do i_catch = 1, basin%catchment_count
            exchange%catchment_q_current(i_catch) = exchange%groundwater_q(i_catch) &
                & + exchange%subsurface_q(i_catch) + exchange%surface_q(i_catch)
        end do
        if (.not. uses_hydraulic_substeps(river_coefficients)) return
        outer_start = real(i_step - 1, real64)*real(settings%model_timestep, real64)
        wind_source = 0
        if (routing_settings%wind_stress_enabled == 1) then
            if (.not. present(wind_speed)) error stop 'Wind stress requires current wind speed'
            call compute_wind_source( &
                & river_coefficients%wind, &
                & wind_speed, &
                & outer_start, &
                & wind_source)
        end if
        if (boundaries%prescribed%enabled) then
            boundaries%prescribed%requested_volume = 0
            boundaries%prescribed%accepted_volume = 0
            boundaries%prescribed%unmet_volume = 0
        end if
        use_extensions = river_coefficients%connections%count > 0 .or. any(wind_source /= 0)
        if (boundaries%prescribed%enabled) use_extensions = use_extensions .or. size(boundaries%prescribed%definitions) > 0
        dt_elapsed = 0
        dt_remaining = real(settings%model_timestep, real64)
        do while (dt_elapsed < dt_remaining)
            start_time = outer_start + dt_elapsed
            call compute_hydraulic_timestep( &
                & settings, &
                & basin, &
                & channels, &
                & routing_settings, &
                & hydraulics, &
                & dt_route)
            call constrain_boundary_timestep( &
                & boundaries%prescribed, &
                & channels, &
                & river_coefficients, &
                & hydraulics, &
                & routing_settings%courant_alpha, &
                & start_time, &
                & dt_route)
            call compute_connection_timestep( &
                & river_coefficients%connections, &
                & hydraulics%water_surface_elevation, &
                & routing_settings%courant_alpha, &
                & dt_route)
            dt_route = min(dt_route, dt_remaining - dt_elapsed)
            if (dt_route <= 0) error stop 'Nonpositive routing timestep'
            call evaluate_boundary_conditions( &
                & boundaries%prescribed, &
                & start_time, &
                & start_time + dt_route, &
                & boundaries%current)
            call advance_hydraulic_discharge( &
                & settings, &
                & basin, &
                & channels, &
                & routing_settings, &
                & river_coefficients, &
                & hydraulics, &
                & boundaries%current, &
                & dt_route, &
                & wind_source)
            call compute_connection_discharge( &
                & river_coefficients%connections, &
                & channels%bankfull_depth, &
                & hydraulics%water_depth, &
                & hydraulics%water_surface_elevation, &
                & dt_route, &
                & hydraulics%connections)
            if (use_extensions) then
                call accept_river_transfers( &
                    & settings, &
                    & basin, &
                    & river_coefficients, &
                    & exchange, &
                    & hydraulics, &
                    & boundaries%prescribed, &
                    & dt_route)
            end if
            if (.not. use_extensions .and. routing_settings%pseudo_2d_enabled == 0) hydraulics%neighbor_q = 0
            dt_elapsed = dt_elapsed + dt_route
            call advance_hydraulic_continuity( &
                & settings, &
                & basin, &
                & channels, &
                & routing_settings, &
                & river_coefficients, &
                & exchange, &
                & hydraulics, &
                & diagnostics, &
                & dt_route, &
                & dt_elapsed, &
                & dt_remaining)
        end do
    end subroutine advance_river_system

end module river_step
