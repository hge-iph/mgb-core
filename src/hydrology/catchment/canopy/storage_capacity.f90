module canopy_storage_capacity

    use, intrinsic :: iso_fortran_env, only: real32, real64
    implicit none
    private
    public :: solve_interception

contains

    subroutine solve_interception( &
        & p, &
        & si, &
        & lai, &
        & et_int_pot, &
        & et_int, &
        & f_et, &
        & canopy_storage_per_lai, &
        & model_timestep)
        real(real64), intent(inout) :: p
        real(real64), intent(inout) :: si
        real(real64), intent(in) :: lai
        real(real64), intent(in) :: et_int_pot
        real(real64), intent(out) :: et_int
        real(real64), intent(out) :: f_et
        real(real32), intent(in) :: canopy_storage_per_lai
        real(real32), intent(in) :: model_timestep
        real(real64) :: si_m
        real(real64) :: si_a

        si_m = canopy_storage_per_lai*lai*(model_timestep/86400.)
        si_a = min(si + p, si_m)
        p = p - (si_a - si)
        et_int = min(et_int_pot, si_a)
        si = si_a - et_int
        f_et = (et_int_pot - et_int)/et_int_pot
    end subroutine solve_interception

end module canopy_storage_capacity
