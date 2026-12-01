module river_step

    use, intrinsic :: iso_fortran_env, only: int32, real64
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
            & water_diagnostics
        use river_channel_routing, only: &
            & uses_hydraulic_substeps, &
            & advance_network_routing, &
            & compute_hydraulic_timestep, &
            & advance_hydraulic_discharge, &
            & advance_hydraulic_continuity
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
        integer(int32), intent(in) :: i_step
        integer(int32) :: i_catch
        real(real64) :: dt_route
        real(real64) :: dt_elapsed
        real(real64) :: dt_remaining

        associate ( &
            & river => diagnostics%river, &
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & q_lat => exchange%catchment_q_current, &    ! catchment discharge current [m3/s]
            & q_bas => exchange%groundwater_q, &          ! groundwater discharge [m3/s]
            & q_int => exchange%subsurface_q, &           ! subsurface discharge [m3/s]
            & q_sup => exchange%surface_q, &              ! surface discharge [m3/s]
            & v_table => river_coefficients%volume_table, &    ! volume table [m3]
            & res_bc => boundaries%reservoirs, &
            & dt_model => settings%model_timestep, &    ! model timestep [s]
            & q_outer_prev => hydraulics%previous_outer_discharge)    ! previous outer discharge [m3/s]

            call advance_network_routing( &
                & settings, &
                & basin, &
                & channels, &
                & river_coefficients, &
                & boundaries, &
                & exchange, &
                & hydraulics, &
                & river, &
                & i_step, &
                & routing_settings)

            do i_catch = 1, n_catch
                q_lat(i_catch) = q_bas(i_catch) + q_int(i_catch) + q_sup(i_catch)
            end do

            if (.not. uses_hydraulic_substeps(river_coefficients)) return
            call prepare_reservoir_constraints( &
                & reservoir_inputs, &
                & v_table, &
                & i_step, &
                & res_bc)
            dt_elapsed = 0.0
            dt_remaining = real(dt_model, real64)
            do while (dt_elapsed < dt_remaining)
                call compute_hydraulic_timestep( &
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
                    & q_outer_prev, &
                    & i_step, &
                    & dt_elapsed, &
                    & dt_remaining, &
                    & res_bc)
                call advance_hydraulic_discharge( &
                    & settings, &
                    & basin, &
                    & channels, &
                    & routing_settings, &
                    & river_coefficients, &
                    & hydraulics, &
                    & res_bc, &
                    & dt_route)
                call advance_hydraulic_continuity( &
                    & settings, &
                    & basin, &
                    & channels, &
                    & routing_settings, &
                    & river_coefficients, &
                    & exchange, &
                    & hydraulics, &
                    & res_bc, &
                    & diagnostics, &
                    & dt_route, &
                    & dt_elapsed, &
                    & dt_remaining)
            end do
        end associate
    end subroutine advance_river_system

end module river_step
