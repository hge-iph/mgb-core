module reservoir_prescribed_release

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: interpolate_prescribed_release

    public :: prepare_prescribed_storage_constraints

contains

    pure function interpolate_prescribed_release( &
        & previous_discharge, &
        & target_discharge, &
        & elapsed, &
        & duration) result(discharge)
        real(real32), intent(in) :: previous_discharge
        real(real64), intent(in) :: target_discharge
        real(real64), intent(in) :: elapsed
        real(real64), intent(in) :: duration
        real(real64) :: discharge
        real(real64) :: q_previous

        ! Keep the prior outer-step real32 rounding and original interpolation order.
        q_previous = previous_discharge
        discharge = q_previous + elapsed/duration*(target_discharge - q_previous)
    end function interpolate_prescribed_release


    subroutine prepare_prescribed_storage_constraints( &
        & data, &
        & volume_table, &
        & i_step, &
        & boundary)
        use reservoir_types, only: &
            & reservoir_data
        use river_types, only: &
            & reservoir_boundary
        type(reservoir_data), intent(in) :: data
        real(real64), intent(in) :: volume_table(:, :)
        integer(int32), intent(in) :: i_step
        type(reservoir_boundary), intent(inout) :: boundary
        integer(int32) :: i_catch
        integer(int32) :: i_active

        ! The prescribed method retains its existing bankfull-volume cap.
        ! Routing owns the hydraulic store and applies this constraint before stage interpolation.
        do i_active = 1, size(data%active_catchments)
            i_catch = data%active_catchments(i_active)
            boundary%storage_limit_active(i_catch) = .false.
            if (data%reservoir_index_by_catchment(i_catch) <= 0) cycle
            if (data%reservoir_start_timestep(i_catch) <= i_step) then
                boundary%storage_limit_active(i_catch) = .true.
                boundary%maximum_storage(i_catch) = volume_table(2, i_catch)
            end if
        end do
    end subroutine prepare_prescribed_storage_constraints

end module reservoir_prescribed_release
