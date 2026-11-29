module surface_energy_surface_radiation_balance

    use, intrinsic :: iso_fortran_env, only: real64
    implicit none
    private
    public :: compute_net_radiation

contains

    pure function compute_net_radiation( &
        & inputs) result(fluxes)
        use land_types, only: &
            & radiation_inputs, &
            & radiation_fluxes
        type(radiation_inputs), intent(in) :: inputs
        type(radiation_fluxes) :: fluxes
        real(real64), parameter :: pi = 3.141592       ! circle constant [1]
        real(real64), parameter :: rho_w = 1000.0      ! water density [kg/m3]
        real(real64), parameter :: sigma = 4.903e-9    ! Stefan-Boltzmann constant [MJ/m2/day/K^4]
        real(real64) :: d                              ! day of year [1]
        real(real64) :: delta                          ! solar declination [rad]
        real(real64) :: omega                          ! sunset hour angle [rad]
        real(real64) :: n_sun                          ! daylight duration [h]
        real(real64) :: d_r                            ! Earth-Sun distance factor [1]
        real(real64) :: r_sn                           ! net shortwave radiation [MJ/m2/day]
        real(real64) :: r_l                            ! net longwave radiation [MJ/m2/day]
        real(real64) :: g                              ! soil heat flux [MJ/m2/day]

        associate ( &
            & lambda_e => fluxes%latent_heat, &              ! latent heat [MJ/kg]
            & e_s => fluxes%saturation_vapour_pressure, &    ! saturation vapour pressure [kPa]
            & e_a => fluxes%actual_vapour_pressure, &        ! actual vapour pressure [kPa]
            & r_top => fluxes%top_radiation, &               ! top radiation [MJ/m2/day]
            & r_short => fluxes%shortwave_radiation, &       ! shortwave radiation [MJ/m2/day]
            & r_net => fluxes%net_radiation, &               ! net radiation [MJ/m2/day]
            & ta => inputs%temperature, &                ! air temperature [deg C]
            & rh => inputs%relative_humidity, &          ! relative humidity [%]
            & doy => inputs%day_of_year, &               ! day of year [1]
            & lat => inputs%latitude, &                  ! latitude [deg]
            & use_series => inputs%use_timeseries, &
            & rad_option => inputs%monthly_option, &
            & solar => inputs%solar, &                   ! solar forcing [h, %, or MJ/m2/day]
            & alb => inputs%albedo, &                    ! albedo [1]
            & ta_prev => inputs%previous_temperature)    ! previous air temperature [deg C]

            lambda_e = 2.501 - 0.002361*ta
            e_s = 0.6108*exp((17.27*ta)/(237.3 + ta))
            e_a = e_s*rh/100.0
            d = doy
            delta = 0.4093*sin((2*pi/365.0)*d - 1.405)
            omega = acos(-tand(lat)*tan(delta))
            n_sun = 24*omega/pi
            d_r = 1.0 + 0.033*cos(2*pi*d/365.0)
            r_top = 15.392*d_r*(omega*sind(lat)*sin(delta) + cosd(lat)*cos(delta)*sin(omega))
            r_top = r_top/1000.0
            r_top = r_top*rho_w*lambda_e

            if (use_series == 0) then
                if (rad_option == 0) then
                    r_short = r_top*(0.25 + 0.5*solar/n_sun)
                elseif (rad_option == 1) then
                    r_short = r_top*(0.25 + 0.5*solar/100.)
                elseif (rad_option == 2) then
                    r_short = solar
                end if
            else
                r_short = solar
            end if

            r_sn = r_short*(1 - alb)
            r_l = sigma*(ta + 273.2)**4.0
            r_l = r_l*(0.34 - 0.14*(e_a)**0.5)
            r_l = r_l*(1.0*r_short/r_top + 0.0)
            g = 0.38*(ta - ta_prev)
            r_net = r_sn - r_l - g
        end associate
    end function compute_net_radiation

end module surface_energy_surface_radiation_balance
