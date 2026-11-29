module river_step

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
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
            & river_boundaries, &
            & land_river_exchange, &
            & river_state
        use reservoir_types, only: &
            & reservoir_data
        use diagnostics_types, only: &
            & water_diagnostics, &
            & output_buffers
        use river_channel_routing, only: &
            & route_muskingum_cunge_network, &
            & calculate_inertial_timestep, &
            & calculate_inertial_discharge, &
            & update_inertial_continuity
        use reservoir_operation, only: &
            & prepare_reservoir_constraints, &
            & compute_reservoir_releases
        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(in) :: river_coefficients
        type(river_boundaries), intent(inout) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(reservoir_data), intent(in) :: reservoir_inputs
        type(water_diagnostics), intent(inout) :: diagnostics
        type(output_buffers), intent(inout) :: outputs
        integer(int32), intent(in) :: i_step
        integer(int32) :: i_catch
        real(real64) :: dt_route
        real(real64) :: dt_elapsed
        real(real64) :: dt_remaining

        if (river_coefficients%routing_method(1) == 0) then
            call route_muskingum_cunge_network( &
                & settings, &
                & basin, &
                & channels, &
                & river_coefficients, &
                & boundaries, &
                & exchange, &
                & hydraulics, &
                & outputs, &
                & i_step)
        end if

        do i_catch = 1, basin%catchment_count
            exchange%catchment_q_current(i_catch) = exchange%groundwater_q(i_catch) + exchange%subsurface_q(i_catch) + &
                & exchange%surface_q(i_catch)
        end do

        if (river_coefficients%inertial_catchment_count <= 0) return
        call prepare_reservoir_constraints( &
            & reservoir_inputs, &
            & river_coefficients%volume_table, &
            & i_step, &
            & boundaries%reservoirs)
        dt_elapsed = 0.0
        dt_remaining = real(settings%model_timestep, real64)
        do while (dt_elapsed < dt_remaining)
            call calculate_inertial_timestep( &
                & settings, &
                & basin, &
                & channels, &
                & routing_settings, &
                & hydraulics, &
                & dt_route)
            dt_route = min(dt_route, dt_remaining - dt_elapsed)
            dt_elapsed = dt_elapsed + dt_route
            call compute_reservoir_releases( &
                & reservoir_inputs, &
                & hydraulics%previous_outer_discharge, &
                & i_step, &
                & dt_elapsed, &
                & dt_remaining, &
                & boundaries%reservoirs)
            call calculate_inertial_discharge( &
                & settings, &
                & basin, &
                & channels, &
                & routing_settings, &
                & river_coefficients, &
                & hydraulics, &
                & boundaries%reservoirs, &
                & dt_route)
            call update_inertial_continuity( &
                & settings, &
                & basin, &
                & channels, &
                & routing_settings, &
                & river_coefficients, &
                & exchange, &
                & hydraulics, &
                & boundaries%reservoirs, &
                & diagnostics, &
                & outputs, &
                & dt_route, &
                & dt_elapsed, &
                & dt_remaining)
        end do
    end subroutine advance_river_system

end module river_step
