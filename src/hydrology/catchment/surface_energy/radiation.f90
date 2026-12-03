module radiation

    use, intrinsic :: iso_fortran_env, only: real64
    implicit none
    private
    public :: calculate_net_radiation

contains

    subroutine calculate_net_radiation( &
        & solar, &
        & ta, &
        & t_prev, &
        & rh, &
        & alb, &
        & lat, &
        & lambda_e, &
        & r_net, &
        & r_top, &
        & r_short, &
        & e_a, &
        & e_s)
        use radiation_balance, only: surface_radiation_balance
        use config, only: &
            & use_radiation_timeseries, &
            & monthly_radiation_option
        use state, only: day_of_year
        real(real64), intent(in) :: solar
        real(real64), intent(in) :: ta
        real(real64), intent(in) :: t_prev
        real(real64), intent(in) :: rh
        real(real64), intent(in) :: alb
        real(real64), intent(in) :: lat
        real(real64), intent(out) :: lambda_e
        real(real64), intent(out) :: r_net
        real(real64), intent(out) :: r_top
        real(real64), intent(out) :: r_short
        real(real64), intent(out) :: e_a
        real(real64), intent(out) :: e_s

        call surface_radiation_balance( &
            & solar, &
            & ta, &
            & t_prev, &
            & rh, &
            & alb, &
            & lat, &
            & lambda_e, &
            & r_net, &
            & r_top, &
            & r_short, &
            & e_a, &
            & e_s, &
            & day_of_year, &
            & use_radiation_timeseries, &
            & monthly_radiation_option)
    end subroutine calculate_net_radiation

end module radiation
