module radiation_balance

    use, intrinsic :: iso_fortran_env, only: int32, real64
    implicit none
    private
    public :: surface_radiation_balance

contains

    subroutine surface_radiation_balance( &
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

        integer(int32), intent(in) :: day_of_year
        integer(int32), intent(in) :: use_radiation_timeseries
        integer(int32), intent(in) :: monthly_radiation_option

        ! Symbols:
        ! solar    solar forcing [hours, percent, or MJ/m2/day by option]
        ! ta       air temperature [deg C]
        ! t_prev   previous-step air temperature [deg C]
        ! rh       relative humidity [%]
        ! alb      albedo [1]
        ! lat      catchment latitude [deg]
        ! lambda_e latent heat [MJ/kg]
        ! r_net    net radiation [MJ/m2/day]
        ! r_top    top-of-atmosphere radiation [MJ/m2/day]
        ! r_short  surface shortwave radiation [MJ/m2/day]
        ! e_a      actual vapor pressure [kPa]
        ! e_s      saturation vapor pressure [kPa]
        ! pi       circle constant [1]
        ! rho_w    water density [kg/m3]
        ! sigma    Stefan-Boltzmann constant [MJ/(m2 day K4)]
        ! d        day of year [day]
        ! delta    solar declination [rad]
        ! omega    sunset hour angle [rad]
        ! n_sun    maximum sunshine duration [hours]
        ! d_r      relative Earth-Sun distance [1]
        ! r_sn     net shortwave radiation [MJ/m2/day]
        ! r_l      net longwave radiation [MJ/m2/day]
        ! g        ground heat flux [MJ/m2/day]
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
        real(real64), parameter :: pi = 3.141592
        real(real64), parameter :: rho_w = 1000.0
        real(real64), parameter :: sigma = 4.903e-9
        real(real64) :: d
        real(real64) :: delta
        real(real64) :: omega
        real(real64) :: n_sun
        real(real64) :: d_r
        real(real64) :: r_sn
        real(real64) :: r_l
        real(real64) :: g

        lambda_e = 2.501 - 0.002361*ta
        e_s = 0.6108*exp((17.27*ta)/(237.3 + ta))
        e_a = e_s*rh/100.0
        d = day_of_year
        delta = 0.4093*sin((2*pi/365.0)*d - 1.405)
        omega = acos(-tand(lat)*tan(delta))
        n_sun = 24*omega/pi
        d_r = 1.0 + 0.033*cos(2*pi*d/365.0)
        r_top = 15.392*d_r*(omega*sind(lat)*sin(delta) + cosd(lat)*cos(delta)*sin(omega))
        r_top = r_top/1000.0
        r_top = r_top*rho_w*lambda_e

        if (use_radiation_timeseries == 0) then
            if (monthly_radiation_option == 0) then
                r_short = r_top*(0.25 + 0.5*solar/n_sun)
            elseif (monthly_radiation_option == 1) then
                r_short = r_top*(0.25 + 0.5*solar/100.)
            elseif (monthly_radiation_option == 2) then
                r_short = solar
            end if
        else
            r_short = solar
        end if

        r_sn = r_short*(1 - alb)
        r_l = sigma*(ta + 273.2)**4.0
        r_l = r_l*(0.34 - 0.14*(e_a)**0.5)
        r_l = r_l*(1.0*r_short/r_top + 0.0)
        g = 0.38*(ta - t_prev)
        r_net = r_sn - r_l - g

    end subroutine surface_radiation_balance

end module radiation_balance
