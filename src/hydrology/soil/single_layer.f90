module soil_single_layer

    use, intrinsic :: iso_fortran_env, only: real64
    implicit none
    private
    public :: solve_single_layer

contains

    pure function solve_single_layer( &
        & initial_water, &
        & coefficients, &
        & inputs) result(solution)
        use land_types, only: &
            & soil_hru_parameters, &
            & soil_inputs, &
            & soil_solution
        real(real64), intent(in) :: initial_water
        type(soil_hru_parameters), intent(in) :: coefficients
        type(soil_inputs), intent(in) :: inputs
        type(soil_solution) :: solution
        real(real64) :: w          ! soil-water storage [mm]
        real(real64) :: et_soil    ! soil evapotranspiration [mm/step]
        real(real64) :: cap        ! capillary rise [mm/day, then mm/step]
        real(real64) :: wc         ! capillary activation fraction [1]
        real(real64) :: k_inf      ! floodplain infiltration rate [mm/day]
        real(real64) :: d_sup      ! surface runoff [mm/step]
        real(real64) :: d_int      ! subsurface drainage [mm/day, then mm/step]
        real(real64) :: d_bas      ! groundwater drainage [mm/day, then mm/step]
        real(real64) :: d_infil    ! floodplain infiltration [mm/day, then mm/step]
        real(real64) :: w_int      ! subsurface drainage threshold [mm]
        real(real64) :: w_bas      ! groundwater drainage threshold [mm]
        real(real64) :: w_cap      ! capillary activation threshold [mm]
        real(real64) :: shape      ! ARNO storage-curve residual [1]
        real(real64) :: w_prev     ! initial storage for balance retries [mm]
        real(real64) :: p_eff      ! exposed-area throughfall [mm/step]

        associate ( &
            & use_dry_fix => solution%dry_fallback, &
            & w_next => solution%water, &                                  ! water [mm]
            & et_actual => solution%fluxes%actual_et, &                    ! actual et [mm/step]
            & d_sup_out => solution%fluxes%surface_runoff, &               ! surface runoff [mm/step]
            & d_int_out => solution%fluxes%subsurface_drainage, &          ! subsurface drainage [mm/step]
            & d_bas_out => solution%fluxes%groundwater_drainage, &         ! groundwater drainage [mm/step]
            & cap_out => solution%fluxes%capillary_rise, &                 ! capillary rise [mm/step]
            & d_flood_out => solution%fluxes%floodplain_infiltration, &    ! floodplain infiltration [mm/step]
            & et_pot => inputs%et_demand, &          ! et demand [mm/step]
            & p => inputs%throughfall, &             ! throughfall [mm/step]
            & use_flood => inputs%floodplain_coupling, &
            & a_flood => inputs%flooded_area, &      ! flooded area [km2]
            & a_catch => inputs%catchment_area, &    ! catchment area [km2]
            & dt => inputs%timestep, &               ! model timestep [s]
            & cap_max => coefficients%max_capillary_flux, &              ! max capillary flux [mm/day]
            & cap_frac => coefficients%capillary_threshold, &            ! capillary threshold [1]
            & k_flood => coefficients%floodplain_infiltration_rate, &    ! floodplain infiltration rate [mm/day]
            & wm => coefficients%max_water, &                            ! maximum soil-water storage [mm]
            & b => coefficients%arno_shape, &                            ! ARNO shape parameter [1]
            & k_bas => coefficients%groundwater_conductivity, &          ! groundwater conductivity [mm/day]
            & k_int => coefficients%subsurface_conductivity, &           ! subsurface conductivity [mm/day]
            & lambda => coefficients%pore_size_index)                    ! Brooks-Corey pore-size index [1]

            use_dry_fix = .false.
            w = initial_water
            et_soil = et_pot
            cap = cap_max
            wc = cap_frac
            k_inf = k_flood
            ! The Brooks-Corey pore-size index controls subsurface drainage; typical
            ! values range from 0.165 for clay to 0.694 for sand (Rawls).

            ! Limit the activation fraction to keep capillary demand bounded.
            if (wc > 0.1) wc = 0.1

            w_bas = wc*wm

            ! Use the groundwater-generation threshold for subsurface flow as well.
            w_int = w_bas

            w_cap = wc*wm
            ! Upward capillary flow begins below this soil-water threshold.

            ! The ARNO storage curve partitions rainfall into infiltration and runoff.
            if (p .gt. 0.0) then
                shape = (1.-w/wm)**(1./(b + 1.)) - p/((b + 1.)*wm)

                if (shape .le. 0.0) then
                    ! Rainfall fills the remaining soil-water capacity.
                    d_sup = max(p - (wm - w), 0.0)
                else
                    d_sup = max(p - (wm - w) + wm*(shape)**(b + 1.), 0.0)
                end if
            else
                d_sup = 0.0
            end if

            ! Groundwater drainage grows linearly above its activation threshold.
            if (w .ge. w_bas) then
                d_bas = k_bas*(w - w_bas)/(wm - w_bas)
            else
                d_bas = 0.0
            end if

            ! Bremicker's capillary flux decreases with soil-water storage.
            cap = max(cap*(w_cap - w)/w_cap, 0.0)

            ! Brooks-Corey drainage uses storage above the subsurface threshold.
            if (w .le. w_int) then
                d_int = 0.0
            else
                d_int = k_int*((w - w_int)/(wm - w_int))**(3.+2./lambda)
            end if

            ! Limit drainage as hydraulic conductivity falls during drying.
            d_int = min(d_int, w/10.0)
            d_int = max(d_int, 0.0)

            ! Deficit corrections retry the balance from this initial storage.
            w_prev = w
            p_eff = p

            ! Floodplain coupling applies fluxes over flooded and exposed areas.
            if (.not. use_flood) then
                d_infil = 0.0
            else
                ! Limit floodplain infiltration to the subsurface rate or 20 mm/day.
                k_inf = min(k_int, 20.0)
                d_infil = (a_flood/a_catch)*k_inf*(1 - w/wm)**1

                d_sup = d_sup*max(a_catch - a_flood, 0.0)/a_catch
                p_eff = p_eff*max(a_catch - a_flood, 0.0)/a_catch
                et_soil = et_soil*max(a_catch - a_flood, 0.0)/a_catch

            end if
            d_infil = max(d_infil, 0.0)

            ! Convert to time-step when necessary (smaller than daily)
            cap = cap*dt/86400.
            d_int = d_int*dt/86400.
            d_bas = d_bas*dt/86400.
            d_infil = d_infil*dt/86400.

            ! Close the balance by reducing ET, then groundwater, subsurface and
            ! surface drainage in that order when the proposed storage is negative.
            do

                w = w + p_eff + (d_infil + cap - et_soil - d_sup - d_int - d_bas)
                ! Snap small residuals to the physical storage bounds.
                if (w < wm + 0.01 .and. w > wm) w = wm
                if (w > -0.01 .and. w < 0.0) w = 0.0
                if (w > wm) then
                    d_sup = d_sup + w - wm
                    w = w_prev

                elseif (w < 0.0) then

                    et_soil = et_soil - (-w)
                    if (et_soil >= 0.0) then
                        w = w_prev
                        cycle
                    end if
                    w = et_soil
                    et_soil = 0.0

                    d_bas = d_bas - (-w)
                    if (d_bas >= 0.0) then
                        w = w_prev
                        cycle
                    end if
                    w = d_bas
                    !accept storage as the residual
                    d_bas = 0.0

                    d_int = d_int - (-w)
                    if (d_int >= 0.0) then
                        w = w_prev
                        cycle
                    end if
                    w = d_int
                    !accept storage as the residual
                    d_int = 0.0

                    d_sup = d_sup - (-w)
                    if (d_sup >= 0.0) then
                        w = w_prev
                        cycle
                    end if
                    d_sup = 0.0

                    ! The legacy fallback accepts a small residual store after
                    ! all removable outflows have been exhausted.
                    use_dry_fix = .true.
                    w = 0.001
                    exit
                else
                    exit
                end if

            end do

            w_next = w
            et_actual = et_soil
            d_sup_out = d_sup
            d_int_out = d_int
            d_bas_out = d_bas
            cap_out = cap
            d_flood_out = d_infil
        end associate
    end function solve_single_layer

end module soil_single_layer
