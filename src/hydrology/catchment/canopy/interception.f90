module interception

    use, intrinsic :: iso_fortran_env, only: int32, real64
    implicit none
    private
    public :: update_interception

contains

    subroutine update_interception( &
        & p, &
        & i_catch, &
        & i_hru, &
        & lai, &
        & et_int_pot, &
        & et_int, &
        & f_et)
        use config, only: &
            & canopy_storage_per_lai, &
            & model_timestep
        use canopy_storage_capacity, only: solve_interception
        use state, only: interception_storage
        integer(int32), intent(in) :: i_catch
        integer(int32), intent(in) :: i_hru
        real(real64), intent(inout) :: p
        real(real64), intent(in) :: lai
        real(real64), intent(in) :: et_int_pot
        real(real64), intent(out) :: et_int
        real(real64), intent(out) :: f_et

        call solve_interception( &
            & p, &
            & interception_storage(i_catch, i_hru), &
            & lai, &
            & et_int_pot, &
            & et_int, &
            & f_et, &
            & canopy_storage_per_lai, &
            & model_timestep)
    end subroutine update_interception

end module interception
