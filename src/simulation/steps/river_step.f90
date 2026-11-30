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
            & advance_hydraulic_continuity, &
            & evaluate_boundary_conditions, &
            & prepare_routing_interval, &
            & constrain_routing_timestep, &
            & propose_routing_transfers, &
            & accept_routing_transfers
        use river_types, only: &
            & river_boundary_conditions, &
            & allocate_boundary_conditions
        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(in) :: river_coefficients
        type(river_boundaries), intent(in) :: boundaries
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
        type(river_boundary_conditions) :: conditions
        integer :: boundary_count

        boundary_count = 0
        if (boundaries%prescribed%enabled) boundary_count = size(boundaries%prescribed%definitions)
        if (allocated(diagnostics%river%requested_volume)) then
            if (size(diagnostics%river%requested_volume) /= boundary_count) then
                deallocate (diagnostics%river%requested_volume)
                deallocate (diagnostics%river%accepted_volume)
                deallocate (diagnostics%river%unmet_volume)
            end if
        end if
        if (.not. allocated(diagnostics%river%requested_volume)) then
            allocate (diagnostics%river%requested_volume(boundary_count))
            allocate (diagnostics%river%accepted_volume(boundary_count))
            allocate (diagnostics%river%unmet_volume(boundary_count))
        end if
        diagnostics%river%requested_volume = 0
        diagnostics%river%accepted_volume = 0
        diagnostics%river%unmet_volume = 0
        call advance_network_routing( &
            & settings, &
            & basin, &
            & channels, &
            & river_coefficients, &
            & boundaries, &
            & exchange, &
            & hydraulics, &
            & diagnostics%river, &
            & i_step, &
            & routing_settings)
        do i_catch = 1, basin%catchment_count
            exchange%catchment_q_current(i_catch) = exchange%groundwater_q(i_catch) &
                & + exchange%subsurface_q(i_catch) + exchange%surface_q(i_catch)
        end do
        if (.not. uses_hydraulic_substeps(river_coefficients)) return
        outer_start = real(i_step - 1, real64)*real(settings%model_timestep, real64)
        call allocate_boundary_conditions( &
            & conditions, &
            & basin%catchment_count)
        call prepare_routing_interval(river_coefficients, outer_start, wind_source, wind_speed)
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
            call constrain_routing_timestep(boundaries, channels, river_coefficients, hydraulics, &
                & routing_settings%courant_alpha, start_time, dt_route)
            dt_route = min(dt_route, dt_remaining - dt_elapsed)
            if (dt_route <= 0) error stop 'Nonpositive routing timestep'
            call evaluate_boundary_conditions( &
                & boundaries%prescribed, &
                & start_time, &
                & start_time + dt_route, &
                & conditions, &
                & diagnostics%river)
            call propose_routing_transfers( &
                & settings, &
                & basin, &
                & channels, &
                & routing_settings, &
                & river_coefficients, &
                & hydraulics, &
                & conditions, &
                & dt_route, &
                & wind_source)
            call accept_routing_transfers(settings, basin, river_coefficients, exchange, hydraulics, &
                & boundaries, diagnostics%river, dt_route)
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
