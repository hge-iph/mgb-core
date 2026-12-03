module reservoirs

    use, intrinsic :: iso_fortran_env, only: int32, real64
    implicit none
    private
    public :: initialize_reservoir_state, apply_reservoir_release, apply_reservoir_limit

contains

    subroutine initialize_reservoir_state
        use parameters, only: reservoir_index_by_catchment

        reservoir_index_by_catchment = 0
    end subroutine initialize_reservoir_state

    subroutine apply_reservoir_release( &
        & i_catch, &
        & i_step, &
        & elapsed, &
        & duration, &
        & discharge)
        use config, only: &
            & prescribed_release_method, &
            & reservoir_method
        use forcing, only: reservoir_outflow
        use parameters, only: reservoir_index_by_catchment
        use state, only: previous_outer_discharge
        use prescribed_release, only: interpolate_release
        integer(int32), intent(in) :: i_catch
        integer(int32), intent(in) :: i_step
        real(real64), intent(in) :: elapsed
        real(real64), intent(in) :: duration
        real(real64), intent(inout) :: discharge
        integer(int32) :: i_res

        i_res = reservoir_index_by_catchment(i_catch)
        if (i_res <= 0) return
        select case (reservoir_method)
        case (prescribed_release_method)
            if (reservoir_outflow(i_step, i_res) > -0.01) then
                discharge = interpolate_release(previous_outer_discharge(i_catch), reservoir_outflow(i_step, i_res), &
                    & elapsed, duration)
            end if
        case default
            error stop 'Unknown reservoir method'
        end select
    end subroutine apply_reservoir_release

    subroutine apply_reservoir_limit( &
        & i_catch, &
        & i_step, &
        & volume)
        use config, only: &
            & prescribed_release_method, &
            & reservoir_method
        use parameters, only: &
            & reservoir_index_by_catchment, &
            & reservoir_start_timestep, &
            & volume_table
        use prescribed_release, only: limit_storage
        integer(int32), intent(in) :: i_catch
        integer(int32), intent(in) :: i_step
        real(real64), intent(inout) :: volume

        if (reservoir_index_by_catchment(i_catch) <= 0) return
        select case (reservoir_method)
        case (prescribed_release_method)
            if (i_step >= reservoir_start_timestep(i_catch)) volume = limit_storage(volume, volume_table(2, i_catch))
        case default
            error stop 'Unknown reservoir method'
        end select
    end subroutine apply_reservoir_limit

end module reservoirs
