module penman_monteith

    use, intrinsic :: iso_fortran_env, only: real32, real64
    implicit none
    private
    public :: calculate_penman_monteith

contains

    subroutine calculate_penman_monteith( &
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
        & f_rs)
        real(real64), intent(in) :: w    ! soil-water storage [mm]
        real(real64), intent(in) :: wm    ! maximum soil-water storage [mm]
        real(real64), intent(in) :: pa    ! air pressure [kPa]
        real(real64), intent(in) :: ta    ! air temperature [deg C]
        real(real64), intent(in) :: wind    ! wind speed [m/s]
        real(real64), intent(in) :: z_veg    ! vegetation height [m]
        real(real64), intent(in) :: rs_input    ! vegetation surface resistance [s/m]
        real(real64), intent(in) :: lambda_e    ! latent heat [MJ/kg]
        real(real64), intent(in) :: net_radiation    ! net radiation supplied by radiation balance [MJ/m2/day]
        real(real64), intent(in) :: e_a    ! actual vapour pressure [kPa]
        real(real64), intent(in) :: e_s    ! saturation vapour pressure [kPa]
        real(real64), intent(out) :: et_int_pot    ! potential interception evapotranspiration depth [mm per step]
        real(real64), intent(out) :: et_water_pot    ! potential open-water evapotranspiration depth [mm per step]
        real(real64), intent(out) :: et_soil    ! soil ET demand before canopy energy sharing [mm/step]
        real(real32), intent(in) :: model_timestep    ! outer timestep duration [s]
        real(real32), intent(in) :: unrestricted_et_soil_water_fraction    ! soil capacity fraction for unrestricted ET [1]
        real(real64), intent(inout) :: f_rs    ! soil resistance factor carried across HRU evaluations [1]
        real(real64), parameter :: rho_w = 1000.0
        real(real64), parameter :: c_p = 0.001013
        real(real64) :: e_d    ! vapor-pressure deficit [kPa]
        real(real64) :: s_e    ! slope of the saturation-vapor-pressure curve [kPa/deg C]
        real(real64) :: gamma    ! psychrometric constant [kPa/deg C]
        real(real64) :: rho_a    ! air density [kg/m3]
        real(real64) :: z0    ! vegetation roughness length [m]
        real(real64) :: z    ! capped vegetation height [m]
        real(real64) :: u10    ! wind speed at 10 m [m/s]
        real(real64) :: u2    ! wind speed at 2 m [m/s]
        real(real64) :: r_a    ! aerodynamic resistance for vegetation [s/m]
        real(real64) :: r_aw    ! aerodynamic resistance for open water [s/m]
        real(real64) :: w_u    ! upper soil-water threshold [mm]
        real(real64) :: w_w    ! wilting soil-water threshold [mm]
        real(real64) :: rs    ! surface resistance [s/m]
        real(real64) :: r_net    ! net radiation flux [MJ/(m2 s)]

        rs = rs_input
        r_net = net_radiation
        e_d = e_s - e_a
        gamma = 0.0016286*pa/lambda_e
        s_e = (4098.0*e_s)/((237.3 + ta)**2.)
        rho_a = 3.486*(pa/(275.0 + ta))
        r_net = r_net/(3600.0*24.0)
        z0 = 0.1*z_veg
        u10 = wind + 0.1
        u2 = u10/((log(10.0/z0))/log(2.0/z0))
        z = min(z_veg, 12.5)
        r_a = ((log((10.-z*0.67)/(z*0.123)))*(log((10.-z*0.67)/(z*0.0123))))/(0.41*0.41*u10)
        r_aw = (4.72*(log(2./0.00137))**2.)/(1.+0.536*u2)
        w_u = unrestricted_et_soil_water_fraction*wm
        w_w = 0.1*wm

        if (wm < 0.1) then
            rs = 0.0
        else
            if (w .le. w_w) then
                rs = 999999999.0
            elseif (w .lt. w_u) then
                f_rs = (w - w_w)/(w_u - w_w)
                f_rs = 1./f_rs
            else
                f_rs = 1.0
            end if
            rs = f_rs*rs
        end if

        et_int_pot = ((s_e*r_net + rho_a*c_p*e_d/r_a)/(s_e + gamma*(1.0 + 0.0/r_a)))*((1000.0*model_timestep)/(lambda_e*rho_w))
        et_water_pot = ((s_e*r_net + rho_a*c_p*e_d/r_aw)/(s_e + gamma*(1.0 + 0.0/r_aw)))*((1000.0*model_timestep)/(lambda_e*rho_w))
        et_soil = ((s_e*r_net + rho_a*c_p*e_d/r_a)/(s_e + gamma*(1.0 + rs/r_a)))*((1000.0*model_timestep)/(lambda_e*rho_w))
    end subroutine calculate_penman_monteith

end module penman_monteith
