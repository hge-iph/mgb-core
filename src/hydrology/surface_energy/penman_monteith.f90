module surface_energy_penman_monteith

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: prepare_penman_monteith
    public :: finish_penman_monteith

contains

    pure function prepare_penman_monteith( &
        & inputs, &
        & radiation, &
        & timestep, &
        & memory) result(context)
        use land_types, only: &
            & evapotranspiration_inputs, &
            & radiation_fluxes, &
            & evapotranspiration_memory, &
            & evapotranspiration_context
        type(evapotranspiration_inputs), intent(in) :: inputs
        type(radiation_fluxes), intent(in) :: radiation
        real(real32), intent(in) :: timestep
        type(evapotranspiration_memory), intent(in) :: memory
        type(evapotranspiration_context) :: context
        real(real64), parameter :: rho_w = 1000.0
        real(real64), parameter :: c_p = 0.001013
        real(real64) :: r_net
        real(real64) :: e_a
        real(real64) :: e_s
        real(real64) :: e_d
        real(real64) :: s_e
        real(real64) :: gamma
        real(real64) :: rho_a
        real(real64) :: z0
        real(real64) :: z
        real(real64) :: u10
        real(real64) :: u2
        real(real64) :: r_a
        real(real64) :: r_aw
        real(real64) :: w_u
        real(real64) :: w_w

        real(real64) :: rs
        real(real64) :: f_rs
        real(real64) :: lambda_e
        rs = inputs%surface_resistance
        f_rs = memory%resistance_factor
        lambda_e = radiation%latent_heat
        r_net = radiation%net_radiation
        e_a = radiation%actual_vapour_pressure
        e_s = radiation%saturation_vapour_pressure
        e_d = e_s - e_a
        gamma = 0.0016286*inputs%air_pressure/lambda_e
        s_e = (4098.0*e_s)/((237.3 + inputs%temperature)**2.)
        rho_a = 3.486*(inputs%air_pressure/(275.0 + inputs%temperature))
        r_net = r_net/(3600.0*24.0)
        z0 = 0.1*inputs%vegetation_height
        u10 = inputs%wind + 0.1
        u2 = u10/((log(10.0/z0))/log(2.0/z0))
        z = min(inputs%vegetation_height, 12.5)
        r_a = ((log((10.-z*0.67)/(z*0.123)))*(log((10.-z*0.67)/(z*0.0123))))/(0.41*0.41*u10)
        r_aw = (4.72*(log(2./0.00137))**2.)/(1.+0.536*u2)
        w_u = 0.8*inputs%max_water
        w_w = 0.1*inputs%max_water

        if (inputs%max_water < 0.1) then
            rs = 0.0
        else
            if (inputs%water .le. w_w) then
                rs = 999999999.0
            elseif (inputs%water .lt. w_u) then
                f_rs = (inputs%water - w_w)/(w_u - w_w)
                f_rs = 1./f_rs
            else
                f_rs = 1.0
            end if
            rs = f_rs*rs
        end if

        context%wet_canopy_demand = ((s_e*r_net + rho_a*c_p*e_d/r_a)/(s_e + gamma*(1.0 + 0.0/r_a)))*((1000.0*timestep)/(lambda_e* &
            & rho_w))
        context%open_water_demand = ((s_e*r_net + rho_a*c_p*e_d/r_aw)/(s_e + gamma*(1.0 + 0.0/r_aw)))*((1000.0*timestep)/ &
            & (lambda_e*rho_w))
        context%vapour_slope = s_e
        context%net_radiation = r_net
        context%air_density = rho_a
        context%vapour_deficit = e_d
        context%aerodynamic_resistance = r_a
        context%psychrometric_constant = gamma
        context%surface_resistance = rs
        context%latent_heat = lambda_e
        context%timestep = timestep
        context%next_resistance_factor = f_rs
    end function prepare_penman_monteith

    pure function finish_penman_monteith( &
        & context, &
        & remaining_energy_fraction) result(et)
        use land_types, only: &
            & evapotranspiration_context
        type(evapotranspiration_context), intent(in) :: context
        real(real64), intent(in) :: remaining_energy_fraction
        real(real64) :: et
        real(real64), parameter :: rho_w = 1000.0
        real(real64), parameter :: c_p = 0.001013
        et = ((context%vapour_slope*context%net_radiation + context%air_density*c_p*context%vapour_deficit/ &
            & context%aerodynamic_resistance)/(context%vapour_slope + context%psychrometric_constant*(1.0 + &
            & context%surface_resistance/context%aerodynamic_resistance)))*((1000.0*context%timestep)/(context%latent_heat*rho_w))
        et = remaining_energy_fraction*et
        et = et*1.0
    end function finish_penman_monteith

end module surface_energy_penman_monteith
