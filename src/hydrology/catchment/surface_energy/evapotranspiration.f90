module surface_evapotranspiration

    use, intrinsic :: iso_fortran_env, only: real64
    implicit none
    private
    public :: calculate_et_demand

contains

    subroutine calculate_et_demand( &
        & w, &
        & wm, &
        & pa, &
        & ta, &
        & wind, &
        & z_veg, &
        & rs_input, &
        & lambda_e, &
        & net_radiation, &
        & e_a, &
        & e_s, &
        & et_int_pot, &
        & et_water_pot, &
        & et_soil)
        use penman_monteith, only: calculate_penman_monteith
        use config, only: &
            & penman_monteith_method, &
            & et_method, &
            & model_timestep, &
            & unrestricted_et_soil_water_fraction
        use state, only: et_resistance_factor
        real(real64), intent(in) :: w
        real(real64), intent(in) :: wm
        real(real64), intent(in) :: pa
        real(real64), intent(in) :: ta
        real(real64), intent(in) :: wind
        real(real64), intent(in) :: z_veg
        real(real64), intent(in) :: rs_input
        real(real64), intent(in) :: lambda_e
        real(real64), intent(in) :: net_radiation
        real(real64), intent(in) :: e_a
        real(real64), intent(in) :: e_s
        real(real64), intent(out) :: et_int_pot
        real(real64), intent(out) :: et_water_pot
        real(real64), intent(out) :: et_soil

        select case (et_method)
        case (penman_monteith_method)
            call calculate_penman_monteith( &
                & w, &
                & wm, &
                & pa, &
                & ta, &
                & wind, &
                & z_veg, &
                & rs_input, &
                & lambda_e, &
                & net_radiation, &
                & e_a, &
                & e_s, &
                & et_int_pot, &
                & et_water_pot, &
                & et_soil, &
                & model_timestep, &
                & unrestricted_et_soil_water_fraction, &
                & et_resistance_factor)
        case default
            error stop 'Unknown et_method'
        end select
    end subroutine calculate_et_demand

end module surface_evapotranspiration
