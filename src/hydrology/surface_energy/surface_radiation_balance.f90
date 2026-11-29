module surface_energy_surface_radiation_balance

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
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

        fluxes%latent_heat = 2.501 - 0.002361*inputs%temperature
        fluxes%saturation_vapour_pressure = 0.6108*exp((17.27*inputs%temperature)/(237.3 + inputs%temperature))
        fluxes%actual_vapour_pressure = fluxes%saturation_vapour_pressure*inputs%relative_humidity/100.0
        d = inputs%day_of_year
        delta = 0.4093*sin((2*pi/365.0)*d - 1.405)
        omega = acos(-tand(inputs%latitude)*tan(delta))
        n_sun = 24*omega/pi
        d_r = 1.0 + 0.033*cos(2*pi*d/365.0)
        fluxes%top_radiation = 15.392*d_r*(omega*sind(inputs%latitude)*sin(delta) + cosd(inputs%latitude)*cos(delta)*sin(omega))
        fluxes%top_radiation = fluxes%top_radiation/1000.0
        fluxes%top_radiation = fluxes%top_radiation*rho_w*fluxes%latent_heat

        if (inputs%use_timeseries == 0) then
            if (inputs%monthly_option == 0) then
                fluxes%shortwave_radiation = fluxes%top_radiation*(0.25 + 0.5*inputs%solar/n_sun)
            elseif (inputs%monthly_option == 1) then
                fluxes%shortwave_radiation = fluxes%top_radiation*(0.25 + 0.5*inputs%solar/100.)
            elseif (inputs%monthly_option == 2) then
                fluxes%shortwave_radiation = inputs%solar
            end if
        else
            fluxes%shortwave_radiation = inputs%solar
        end if

        r_sn = fluxes%shortwave_radiation*(1 - inputs%albedo)
        r_l = sigma*(inputs%temperature + 273.2)**4.0
        r_l = r_l*(0.34 - 0.14*(fluxes%actual_vapour_pressure)**0.5)
        r_l = r_l*(1.0*fluxes%shortwave_radiation/fluxes%top_radiation + 0.0)
        g = 0.38*(inputs%temperature - inputs%previous_temperature)
        fluxes%net_radiation = r_sn - r_l - g

    end function compute_net_radiation

end module surface_energy_surface_radiation_balance
