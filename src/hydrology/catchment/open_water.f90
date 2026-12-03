module open_water

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: update_open_water

contains

    subroutine update_open_water( &
        & routing_mode, &
        & p, &
        & et_water_pot, &
        & area_catch, &
        & hru_pct, &
        & model_timestep, &
        & d_sup, &
        & d_int, &
        & d_bas, &
        & cap, &
        & evaporation)
        integer(int32), intent(in) :: routing_mode
        real(real32), intent(in) :: model_timestep
        real(real64), intent(in) :: p
        real(real64), intent(in) :: et_water_pot
        real(real64), intent(in) :: area_catch
        real(real64), intent(in) :: hru_pct
        real(real64), intent(out) :: d_sup
        real(real64), intent(out) :: d_int
        real(real64), intent(out) :: d_bas
        real(real64), intent(out) :: cap
        real(real64), intent(out) :: evaporation

        d_sup = p
        d_int = 0.0
        d_bas = 0.0
        cap = 0.0
        if (routing_mode == 0) then
            evaporation = (et_water_pot*1000.*area_catch*(hru_pct/100.))/model_timestep
        else
            evaporation = et_water_pot
        end if
    end subroutine update_open_water

end module open_water
