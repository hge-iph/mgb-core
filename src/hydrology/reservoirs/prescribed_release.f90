module prescribed_release

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: interpolate_prescribed_release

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

end module prescribed_release
