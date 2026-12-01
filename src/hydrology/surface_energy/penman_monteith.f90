module surface_energy_penman_monteith

    use, intrinsic :: iso_fortran_env, only: real32, real64
    implicit none
    private
    public :: prepare_penman_monteith
    public :: finish_penman_monteith

contains

    pure function prepare_penman_monteith( &
        & inputs, &
        & radiation, &
        & timestep, &
        & memory, &
        & unrestricted_fraction) result(context)
        use land_types, only: &
            & evapotranspiration_inputs, &
            & radiation_fluxes, &
            & evapotranspiration_memory, &
            & evapotranspiration_context
        type(evapotranspiration_inputs), intent(in) :: inputs
        type(radiation_fluxes), intent(in) :: radiation
        real(real32), intent(in) :: timestep
        type(evapotranspiration_memory), intent(in) :: memory
        real(real32), intent(in) :: unrestricted_fraction
        type(evapotranspiration_context) :: context
        real(real64), parameter :: rho_w = 1000.0    ! water density [kg/m3]
        real(real64), parameter :: c_p = 0.001013    ! air specific heat [MJ/kg/deg C]
        real(real64) :: r_net                        ! net radiation [MJ/m2/s]
        real(real64) :: e_a                          ! actual vapour pressure [kPa]
        real(real64) :: e_s                          ! saturation vapour pressure [kPa]
        real(real64) :: e_d                          ! vapour-pressure deficit [kPa]
        real(real64) :: s_e                          ! saturation vapour-pressure slope [kPa/deg C]
        real(real64) :: gamma                        ! psychrometric constant [kPa/deg C]
        real(real64) :: rho_a                        ! air density [kg/m3]
        real(real64) :: z0                           ! vegetation roughness length [m]
        real(real64) :: z                            ! limited vegetation height [m]
        real(real64) :: u10                          ! wind speed at 10 m [m/s]
        real(real64) :: u2                           ! wind speed at 2 m [m/s]
        real(real64) :: r_a                          ! canopy aerodynamic resistance [s/m]
        real(real64) :: r_aw                         ! open-water aerodynamic resistance [s/m]
        real(real64) :: w_u                          ! upper soil-water threshold [mm]
        real(real64) :: w_w                          ! wilting soil-water threshold [mm]

        real(real64) :: rs                           ! soil surface resistance [s/m]
        real(real64) :: f_rs                         ! soil resistance factor [1]
        real(real64) :: lambda_e                     ! latent heat of vaporization [MJ/kg]

        associate ( &
            & rs_in => inputs%surface_resistance, &    ! surface resistance [s/m]
            & pa => inputs%air_pressure, &             ! air pressure [kPa]
            & ta => inputs%temperature, &              ! air temperature [deg C]
            & z_veg => inputs%vegetation_height, &     ! vegetation height [m]
            & wind => inputs%wind, &                   ! wind speed [m/s]
            & wm => inputs%max_water, &                ! maximum soil-water storage [mm]
            & w => inputs%water, &                     ! soil-water storage [mm]
            & f_rs_saved => memory%resistance_factor, &    ! resistance factor [1]
            & lambda_e_in => radiation%latent_heat, &              ! latent heat [MJ/kg]
            & r_net_in => radiation%net_radiation, &               ! net radiation [MJ/m2/day]
            & e_a_in => radiation%actual_vapour_pressure, &        ! actual vapour pressure [kPa]
            & e_s_in => radiation%saturation_vapour_pressure, &    ! saturation vapour pressure [kPa]
            & et_canopy_pot => context%wet_canopy_demand, &         ! wet canopy demand [mm/step]
            & et_water_pot => context%open_water_demand, &          ! open water demand [mm/step]
            & et_soil_full => context%full_energy_soil_demand, &    ! full energy soil demand [mm/step]
            & f_rs_next => context%next_resistance_factor)          ! next resistance factor [1]

            rs = rs_in
            f_rs = f_rs_saved
            lambda_e = lambda_e_in
            r_net = r_net_in
            e_a = e_a_in
            e_s = e_s_in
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
            w_u = unrestricted_fraction*wm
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

            ! The first factor combines radiation and aerodynamic demand; the
            ! second converts energy into water depth over the model timestep.
            et_canopy_pot = ((s_e*r_net + rho_a*c_p*e_d/r_a)/(s_e + gamma*(1.0 + 0.0/r_a)))*((1000.0*timestep)/(lambda_e*rho_w))
            et_water_pot = ((s_e*r_net + rho_a*c_p*e_d/r_aw)/(s_e + gamma*(1.0 + 0.0/r_aw)))*((1000.0*timestep)/(lambda_e*rho_w))
            et_soil_full = ((s_e*r_net + rho_a*c_p*e_d/r_a)/(s_e + gamma*(1.0 + rs/r_a)))*((1000.0*timestep)/(lambda_e*rho_w))
            f_rs_next = f_rs
        end associate
    end function prepare_penman_monteith

    pure function finish_penman_monteith( &
        & context, &
        & remaining_energy_fraction) result(et)
        use land_types, only: &
            & evapotranspiration_context
        type(evapotranspiration_context), intent(in) :: context
        real(real64), intent(in) :: remaining_energy_fraction
        real(real64) :: et
        associate ( &
            & et_soil_full => context%full_energy_soil_demand)    ! full energy soil demand [mm/step]

            et = remaining_energy_fraction*et_soil_full
            et = et*1.0
        end associate
    end function finish_penman_monteith

end module surface_energy_penman_monteith
