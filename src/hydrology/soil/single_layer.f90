module soil_single_layer

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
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
        real(real64) :: w
        real(real64) :: et_soil
        real(real64) :: cap
        real(real64) :: wc
        real(real64) :: k_inf
        real(real64) :: d_sup
        real(real64) :: d_int
        real(real64) :: d_bas
        real(real64) :: d_infil
        real(real64) :: w_int
        real(real64) :: w_bas
        real(real64) :: w_cap
        real(real64) :: shape
        real(real64) :: w_prev
        real(real64) :: p_eff

        solution%dry_fallback = .false.
        w = initial_water
        et_soil = inputs%et_demand
        cap = coefficients%max_capillary_flux
        wc = coefficients%capillary_threshold
        k_inf = coefficients%floodplain_infiltration_rate
        ! The Brooks-Corey pore-size index controls subsurface drainage; typical
        ! values range from 0.165 for clay to 0.694 for sand (Rawls).

        !limiters
        if (wc > 0.1) wc = 0.1
        !High values of w_cap can lead groundwater_storage getting dry

        w_bas = wc*coefficients%max_water

        ! Use the groundwater-generation threshold for subsurface flow as well.
        w_int = w_bas

        w_cap = wc*coefficients%max_water
        ! w_cap is the limit to start ascending Capillary flux

        ! Calculates direct flow (surface waters)
        if (inputs%throughfall .gt. 0.0) then

            shape = (1.-w/coefficients%max_water)**(1./(coefficients%arno_shape + 1.)) - inputs%throughfall/ &
                & ((coefficients%arno_shape + 1.)*coefficients%max_water)

            if (shape .le. 0.0) then
                ! Rainfall saturates soil

                d_sup = max(inputs%throughfall - (coefficients%max_water - w), 0.0)
                !Fernando & Paulo Correction 25/01/2013)

            else
                ! Rainfall does not saturates soil

                d_sup = max(inputs%throughfall - (coefficients%max_water - w) + coefficients%max_water*(shape) &
                    & **(coefficients%arno_shape + 1.), 0.0)
                !Fernando & Paulo Correction 25/01/2013)

            end if

        else

            d_sup = 0.0
            ! If precipitation is zero, there is no surface flow.

        end if

        ! Calculates groundwater (slow flows)
        if (w .ge. w_bas) then
            d_bas = coefficients%groundwater_conductivity*(w - w_bas)/(coefficients%max_water - w_bas)
            !simple linear approach
        else
            d_bas = 0.0
        end if

        ! Calculate upward capillary flux.
        cap = max(cap*(w_cap - w)/w_cap, 0.0)
        ! Bremicker.

        ! Calculates subsurface flow (intermediate)
        ! uses Brooks & Corey relation (5.6 from Handbook of Hydrology)
        if (w .le. w_int) then
            d_int = 0.0
            ! No drainage in low moisture condition
        else
            d_int = coefficients%subsurface_conductivity*((w - w_int)/(coefficients%max_water - w_int))**(3.+2./ &
                & coefficients%pore_size_index)
        end if

        ! Limits drainage to avoid negative storage
        d_int = min(d_int, w/10.0)
        ! this assumptions are ok cause
        d_int = max(d_int, 0.0)
        ! hydr. conductivy can drop fast

        ! Updates in-soil stored water for calibration
        w_prev = w
        p_eff = inputs%throughfall

        !Calculates infiltration from floodplain (Inertial module only)
        if (.not. inputs%floodplain_coupling) then
            d_infil = 0.0
            !Inertial module is disabled
        else
            ! Limit floodplain infiltration to the subsurface rate or 20 mm/day.
            k_inf = min(coefficients%subsurface_conductivity, 20.0)
            !Infilttration rate when Inertial module is enabled !in mm/day
            d_infil = (inputs%flooded_area/inputs%catchment_area)*k_inf*(1 - w/coefficients%max_water)**1

            !Correcting fluxes due to flooded area
            d_sup = d_sup*max(inputs%catchment_area - inputs%flooded_area, 0.0)/inputs%catchment_area
            p_eff = p_eff*max(inputs%catchment_area - inputs%flooded_area, 0.0)/inputs%catchment_area
            et_soil = et_soil*max(inputs%catchment_area - inputs%flooded_area, 0.0)/inputs%catchment_area

        end if
        d_infil = max(d_infil, 0.0)

        ! Convert to time-step when necessary (smaller than daily)
        cap = cap*inputs%timestep/86400.
        d_int = d_int*inputs%timestep/86400.
        d_bas = d_bas*inputs%timestep/86400.
        d_infil = d_infil*inputs%timestep/86400.

        ! Starts vertical balance loop
        !  ends only if calculated storage is not negative
        do

            w = w + p_eff + (d_infil + cap - et_soil - d_sup - d_int - d_bas)
            !updates water balance with corrected variables according to flooded area

            ! New adjustment (Paiva)
            ! Considers adjusting evapotranspiration and drainage
            if (w < coefficients%max_water + 0.01 .and. w > coefficients%max_water) w = coefficients%max_water
            if (w > -0.01 .and. w < 0.0) w = 0.0
            if (w > coefficients%max_water) then
                d_sup = d_sup + w - coefficients%max_water
                w = w_prev

            elseif (w < 0.0) then

                et_soil = et_soil - (-w)
                if (et_soil >= 0.0) then
                    w = w_prev
                    cycle
                end if
                w = et_soil
                !accept storage as the residual
                et_soil = 0.0
                !then zero evaporation

                ! reduces percolation
                d_bas = d_bas - (-w)
                if (d_bas >= 0.0) then
                    w = w_prev
                    cycle
                end if
                ! percolation is zero but water balance is not closed
                w = d_bas
                !accept storage as the residual
                d_bas = 0.0
                !zero groundwater flux

                ! reduces subsurface
                d_int = d_int - (-w)
                if (d_int >= 0.0) then
                    w = w_prev
                    cycle
                end if
                ! subsurface is zero but water balance is not closed
                w = d_int
                !accept storage as the residual
                d_int = 0.0

                ! reduces surface water
                d_sup = d_sup - (-w)
                if (d_sup >= 0.0) then
                    w = w_prev
                    cycle
                end if
                d_sup = 0.0

                ! surface water is zero but water balance didnt close
                ! nothing to do anymore.
                solution%dry_fallback = .true.
                w = 0.001
                exit
            else
                exit
            end if

        end do

        solution%water = w
        solution%fluxes%actual_et = et_soil
        solution%fluxes%surface_runoff = d_sup
        solution%fluxes%subsurface_drainage = d_int
        solution%fluxes%groundwater_drainage = d_bas
        solution%fluxes%capillary_rise = cap
        solution%fluxes%floodplain_infiltration = d_infil
    end function solve_single_layer

end module soil_single_layer
