module prescribed_release

    use, intrinsic :: iso_fortran_env, only: real32, real64
    implicit none
    private
    public :: interpolate_release, limit_storage

contains

    pure function interpolate_release( &
        & previous_discharge, &
        & target, &
        & elapsed, &
        & duration) result(discharge)
        real(real32), intent(in) :: previous_discharge
        real(real64), intent(in) :: target
        real(real64), intent(in) :: elapsed
        real(real64), intent(in) :: duration
        real(real64) :: discharge
        real(real64) :: previous

        previous = previous_discharge
        discharge = previous + elapsed/duration*(target - previous)
    end function interpolate_release

    pure function limit_storage( &
        & volume, &
        & bankfull_volume) result(limited)
        real(real64), intent(in) :: volume
        real(real64), intent(in) :: bankfull_volume
        real(real64) :: limited

        limited = min(volume, bankfull_volume)
    end function limit_storage

end module prescribed_release
