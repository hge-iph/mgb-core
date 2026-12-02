module river_flow_acceptance

    use, intrinsic :: iso_fortran_env, only: &
        & real64
    use configuration_types, only: &
        & run_settings
    use geometry_types, only: &
        & catchment_geometry
    use river_types, only: &
        & river_parameters, &
        & river_state, &
        & land_river_exchange
    use river_types, only: &
        & boundary_data, &
        & boundary_stage
    use diagnostics_types, only: river_diagnostics
    implicit none
    private
    public :: accept_river_transfers

contains

    subroutine accept_river_transfers( &
        & settings, &
        & basin, &
        & coefficients, &
        & exchange, &
        & hydraulics, &
        & data, &
        & diagnostics, &
        & duration)
        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_parameters), intent(in) :: coefficients
        type(land_river_exchange), intent(in) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(boundary_data), intent(in) :: data
        type(river_diagnostics), intent(inout) :: diagnostics
        real(real64), intent(in) :: duration
        real(real64) :: withdrawal(basin%catchment_count)
        real(real64) :: scale(basin%catchment_count)
        real(real64) :: candidate(basin%catchment_count)
        real(real64) :: local_rate
        real(real64) :: available
        real(real64) :: q
        integer :: i_catch
        integer :: i_down
        integer :: i_face
        integer :: donor
        integer :: index

        withdrawal = 0
        scale = 1
        candidate = hydraulics%inertial_q
        do i_catch = 1, basin%catchment_count
            if (basin%catchment_subbasin(i_catch) < settings%first_subbasin .or. &
                & basin%catchment_subbasin(i_catch) > settings%last_subbasin) cycle
            q = hydraulics%inertial_q(i_catch)
            donor = i_catch
            if (q < 0) donor = coefficients%routing_downstream_catchment(i_catch)
            if (donor > 0) withdrawal(donor) = withdrawal(donor) + abs(q)*duration
        end do
        do i_face = 1, coefficients%connections%count
            donor = coefficients%connections%from_catchment(i_face)
            q = hydraulics%connections%discharge(i_face)
            if (q < 0) donor = coefficients%connections%to_catchment(i_face)
            withdrawal(donor) = withdrawal(donor) + abs(q)*duration
        end do
        do i_catch = 1, basin%catchment_count
            if (basin%catchment_subbasin(i_catch) < settings%first_subbasin .or. &
                & basin%catchment_subbasin(i_catch) > settings%last_subbasin) cycle
            local_rate = exchange%catchment_q_current(i_catch) &
                & - (exchange%potential_open_water_et(i_catch) + exchange%floodplain_infiltration(i_catch) &
                & - real(exchange%throughfall(i_catch), real64))*hydraulics%current_flooded_area(i_catch)*1000000 &
                & /(real(settings%model_timestep, real64)*1000)
            ! Incoming transfers become available after this explicit substep, avoiding circular credit.
            available = hydraulics%previous_water_volume(i_catch) + duration*local_rate
            if (available < -128*epsilon(available)*max(1.0_real64, &
                & abs(hydraulics%previous_water_volume(i_catch)), abs(duration*local_rate))) then
                write (*, *) 'River vertical water-budget deficit: catchment, stored m3, local net m3, deficit m3', &
                    & i_catch, hydraulics%previous_water_volume(i_catch), duration*local_rate, -available
                error stop 'Local vertical fluxes exhaust river water before routing'
            end if
            available = max(available, 0.0_real64)
            if (withdrawal(i_catch) > 0) scale(i_catch) = min(1.0_real64, available/withdrawal(i_catch))
        end do
        do i_catch = 1, basin%catchment_count
            if (basin%catchment_subbasin(i_catch) < settings%first_subbasin .or. &
                & basin%catchment_subbasin(i_catch) > settings%last_subbasin) cycle
            donor = i_catch
            if (hydraulics%inertial_q(i_catch) < 0) donor = coefficients%routing_downstream_catchment(i_catch)
            if (donor > 0) then
                hydraulics%inertial_q(i_catch) = hydraulics%inertial_q(i_catch)*scale(donor)
                hydraulics%flow_velocity(i_catch) = hydraulics%flow_velocity(i_catch)*scale(donor)
            end if
            hydraulics%outgoing_q_current(i_catch) = hydraulics%inertial_q(i_catch)
            if (allocated(diagnostics%channel_forward_volume)) then
                q = hydraulics%inertial_q(i_catch)*duration
                diagnostics%channel_forward_volume(i_catch) = diagnostics%channel_forward_volume(i_catch) + max(q, 0.0_real64)
                diagnostics%channel_reverse_volume(i_catch) = diagnostics%channel_reverse_volume(i_catch) + max(-q, 0.0_real64)
            end if
        end do
        hydraulics%neighbor_q = 0
        do i_face = 1, coefficients%connections%count
            donor = coefficients%connections%from_catchment(i_face)
            if (hydraulics%connections%discharge(i_face) < 0) donor = coefficients%connections%to_catchment(i_face)
            hydraulics%connections%discharge(i_face) = hydraulics%connections%discharge(i_face)*scale(donor)
            q = hydraulics%connections%discharge(i_face)
            if (allocated(diagnostics%lateral_forward_volume)) then
                diagnostics%lateral_forward_volume(i_face) = diagnostics%lateral_forward_volume(i_face) &
                    & + max(q, 0.0_real64)*duration
                diagnostics%lateral_reverse_volume(i_face) = diagnostics%lateral_reverse_volume(i_face) &
                    & + max(-q, 0.0_real64)*duration
            end if
            i_catch = coefficients%connections%from_catchment(i_face)
            i_down = coefficients%connections%to_catchment(i_face)
            hydraulics%neighbor_q(i_catch) = hydraulics%neighbor_q(i_catch) - q
            hydraulics%neighbor_q(i_down) = hydraulics%neighbor_q(i_down) + q
        end do
        if (data%enabled) then
            do index = 1, size(data%definitions)
                i_catch = data%definitions(index)%catchment
                if (data%definitions(index)%condition == boundary_stage) &
                    & diagnostics%requested_volume(index) = diagnostics%requested_volume(index) + candidate(i_catch)*duration
                diagnostics%accepted_volume(index) = diagnostics%accepted_volume(index) + hydraulics%inertial_q(i_catch)*duration
                diagnostics%unmet_volume(index) = diagnostics%unmet_volume(index) &
                    & + abs(candidate(i_catch) - hydraulics%inertial_q(i_catch))*duration
            end do
        end if
    end subroutine accept_river_transfers

end module river_flow_acceptance
