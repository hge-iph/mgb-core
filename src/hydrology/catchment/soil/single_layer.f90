module soil_single_layer

    use, intrinsic :: iso_fortran_env, only: real32, real64
    implicit none
    private
    public :: solve_single_layer

contains

    subroutine solve_single_layer( &
        & p, &
        & et_soil, &
        & w, &
        & wm, &
        & b, &
        & k_int, &
        & k_bas, &
        & lambda, &
        & d_sup, &
        & d_int, &
        & d_bas, &
        & cap, &
        & wc, &
        & d_infil, &
        & dt, &
        & flood_coupled, &
        & area_catch, &
        & k_inf, &
        & flooded_area, &
        & subsurface_drainage_timescale)
        real(real64), intent(in) :: p    ! precipitation [mm per step]
        real(real64), intent(in) :: wm    ! maximum soil-water storage [mm]
        real(real64), intent(in) :: b    ! ARNO saturation-curve parameter [1]
        real(real64), intent(in) :: k_int    ! subsurface conductivity [mm/day]
        real(real64), intent(in) :: k_bas    ! groundwater conductivity [mm/day]
        real(real64), intent(in) :: lambda    ! Brooks-Corey pore-size index [1]
        real(real64), intent(in) :: wc    ! capillary activation fraction [1]
        real(real64), intent(in) :: area_catch    ! catchment area [km2]
        real(real64), intent(in) :: k_inf    ! saturated floodplain infiltration rate [mm/day]
        real(real64), intent(in) :: flooded_area    ! inundated area at the beginning of the outer timestep [km2]
        real(real32), intent(in) :: dt    ! model timestep [s]
        real(real32), intent(in) :: subsurface_drainage_timescale    ! minimum drainage timescale [days]
        logical, intent(in) :: flood_coupled    ! inertial floodplain coupling active
        real(real64), intent(inout) :: et_soil    ! soil evapotranspiration depth [mm per step]
        real(real64), intent(inout) :: w    ! soil-water storage [mm]
        real(real64), intent(inout) :: cap    ! capillary flux [mm/day internally, mm/step on return]
        real(real64), intent(out) :: d_sup    ! surface-runoff depth [mm per step]
        real(real64), intent(out) :: d_int    ! subsurface drainage [mm/day internally, mm/step on return]
        real(real64), intent(out) :: d_bas    ! groundwater drainage [mm/day internally, mm/step on return]
        real(real64), intent(out) :: d_infil    ! floodplain infiltration [mm/day internally, mm/step on return]
        real(real64) :: w_int    ! subsurface-flow soil-water threshold [mm]
        real(real64) :: w_bas    ! groundwater-flow soil-water threshold [mm]
        real(real64) :: w_cap    ! is the limit to start ascending Capillary flux
        real(real64) :: shape    ! ARNO saturation-curve remainder [1]
        real(real64) :: w_prev    ! soil-water storage at iteration start [mm]
        real(real64) :: p_eff    ! effective precipitation [mm per step]

        ! The Brooks-Corey pore-size index controls subsurface drainage; typical
        ! values range from 0.165 for clay to 0.694 for sand (Rawls).

        w_bas = wc*wm

        ! Use the groundwater-generation threshold for subsurface flow as well.
        w_int = w_bas

        w_cap = wc*wm
        ! w_cap is the limit to start ascending Capillary flux

        ! Calculates direct flow (surface waters)
        if (p .gt. 0.0) then

            shape = (1.-w/wm)**(1./(b + 1.)) - p/((b + 1.)*wm)

            if (shape .le. 0.0) then
                ! Rainfall saturates soil

                d_sup = max(p - (wm - w), 0.0)
                !Fernando & Paulo Correction 25/01/2013)

            else
                ! Rainfall does not saturates soil

                d_sup = max(p - (wm - w) + wm*(shape)**(b + 1.), 0.0)
                !Fernando & Paulo Correction 25/01/2013)

            end if

        else

            d_sup = 0.0
            ! If precipitation is zero, there is no surface flow.

        end if

        ! Calculates groundwater (slow flows)
        if (w .ge. w_bas) then
            d_bas = k_bas*(w - w_bas)/(wm - w_bas)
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
            d_int = k_int*((w - w_int)/(wm - w_int))**(3.+2./lambda)
        end if

        ! Bound subsurface drainage by the available storage.
        d_int = min(d_int, w/subsurface_drainage_timescale)
        d_int = max(d_int, 0.0)

        ! Updates in-soil stored water for calibration
        w_prev = w
        p_eff = p

        !Calculates infiltration from floodplain (Inertial module only)
        if (.not. flood_coupled) then
            d_infil = 0.0
            !Inertial module is disabled
        else
            ! Supplied infiltration rate [mm/day]; convert to depth below.
            d_infil = (flooded_area/area_catch)*k_inf*(1 - w/wm)**1

            !Correcting fluxes due to flooded area
            d_sup = d_sup*max(area_catch - flooded_area, 0.0)/area_catch
            p_eff = p_eff*max(area_catch - flooded_area, 0.0)/area_catch
            et_soil = et_soil*max(area_catch - flooded_area, 0.0)/area_catch

        end if
        d_infil = max(d_infil, 0.0)

        ! Convert to time-step when necessary (smaller than daily)
        cap = cap*dt/86400.
        d_int = d_int*dt/86400.
        d_bas = d_bas*dt/86400.
        d_infil = d_infil*dt/86400.

        ! Starts vertical balance loop
        !  ends only if calculated storage is not negative
        do

            w = w + p_eff + (d_infil + cap - et_soil - d_sup - d_int - d_bas)
            !updates water balance with corrected variables according to flooded area

            ! New adjustment (Paiva)
            ! Considers adjusting evapotranspiration and drainage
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

                ! Preserve the dry-soil fallback after exhausting all outgoing fluxes.
                write (*, *) 'Soil went dry'
                w = 0.001
                exit
            else
                exit
            end if

        end do
    end subroutine solve_single_layer

end module soil_single_layer
