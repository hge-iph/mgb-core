module land_step

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: initialize_catchment
    public :: advance_land

contains

    subroutine initialize_catchment( &
        & basin, &
        & weather, &
        & soil_coefficients, &
        & catchment_coefficients, &
        & soil_storage, &
        & canopy, &
        & stores, &
        & exchange)

        use geometry_types, only: &
            & catchment_geometry
        use meteorology_types, only: &
            & atmospheric_forcing
        use land_types, only: &
            & soil_parameters, &
            & catchment_parameters, &
            & soil_state, &
            & canopy_state, &
            & catchment_state
        use river_types, only: &
            & land_river_exchange

        implicit none

        type(catchment_geometry), intent(in) :: basin
        type(atmospheric_forcing), intent(inout) :: weather
        type(soil_parameters), intent(in) :: soil_coefficients
        type(catchment_parameters), intent(in) :: catchment_coefficients
        type(soil_state), intent(inout) :: soil_storage
        type(canopy_state), intent(inout) :: canopy
        type(catchment_state), intent(inout) :: stores
        type(land_river_exchange), intent(inout) :: exchange

        ! Symbols:
        ! i_catch  catchment index [1]
        ! i_hru    HRU index [1]
        ! i_sub    subbasin index [1]
        ! tk_bas   groundwater-reservoir delay [s]
        ! tk_int   subsurface-reservoir delay [s]
        ! tk_sup   surface-reservoir delay [s]
        ! v_bas    initial groundwater-reservoir volume [m3]
        integer(int32) :: i_catch
        integer(int32) :: i_hru
        integer(int32) :: i_sub
        integer(int32) :: tk_bas
        integer(int32) :: tk_int
        integer(int32) :: tk_sup
        real(real64) :: v_bas

        canopy%interception_storage = 0.0
        do i_catch = 1, basin%catchment_count
            i_sub = basin%catchment_subbasin(i_catch)
            do i_hru = 1, basin%hru_count
                soil_storage%soil_water_storage(i_catch, i_hru) = soil_coefficients%max_soil_water_storage(i_sub, i_hru)*0.15
            end do
        end do
        do i_catch = 1, basin%catchment_count
            i_sub = basin%catchment_subbasin(i_catch)
            v_bas = catchment_coefficients%specific_baseflow(i_sub)*basin%catchment_area(i_catch)
            v_bas = v_bas*catchment_coefficients%groundwater_routing_coefficient(i_sub)
            stores%groundwater_storage(i_catch) = v_bas*3600.
            stores%subsurface_storage(i_catch) = 0.0
            stores%surface_storage(i_catch) = 0.0
        end do
        do i_catch = 1, basin%catchment_count
            i_sub = basin%catchment_subbasin(i_catch)
            tk_bas = catchment_coefficients%groundwater_routing_coefficient(i_sub)*3600.
            exchange%groundwater_q(i_catch) = stores%groundwater_storage(i_catch)/tk_bas
            tk_int = catchment_coefficients%subsurface_routing_coefficient(i_sub)* &
                & catchment_coefficients%time_of_concentration(i_catch)
            exchange%subsurface_q(i_catch) = stores%subsurface_storage(i_catch)/tk_int
            tk_sup = catchment_coefficients%surface_routing_coefficient(i_sub)*catchment_coefficients%time_of_concentration(i_catch)
            exchange%surface_q(i_catch) = stores%surface_storage(i_catch)/tk_sup
        end do
        weather%air_temperature = 20.0
    end subroutine initialize_catchment

    subroutine advance_land( &
        & settings, &
        & clock, &
        & basin, &
        & weather_options, &
        & weather, &
        & soil_coefficients, &
        & vegetation, &
        & catchment_coefficients, &
        & soil_storage, &
        & canopy, &
        & stores, &
        & river_coefficients, &
        & boundaries, &
        & exchange, &
        & hydraulics, &
        & diagnostics, &
        & outputs, &
        & et_memory)
        use date_time, only: &
            & calculate_integer_julian_day

        use configuration_types, only: &
            & run_settings, &
            & simulation_clock
        use geometry_types, only: &
            & catchment_geometry
        use meteorology_types, only: &
            & meteorological_options, &
            & atmospheric_forcing
        use land_types, only: &
            & soil_parameters, &
            & vegetation_parameters, &
            & catchment_parameters, &
            & soil_state, &
            & canopy_state, &
            & catchment_state, &
            & evapotranspiration_memory
        use river_types, only: &
            & river_parameters, &
            & river_boundaries, &
            & land_river_exchange, &
            & river_state
        use diagnostics_types, only: &
            & water_diagnostics, &
            & output_buffers

        use surface_energy_radiation, only: &
            & compute_net_radiation
        use canopy_interception, only: &
            & solve_interception
        use surface_energy_evapotranspiration, only: &
            & prepare_evapotranspiration, &
            & compute_soil_et
        use soil_water_balance, only: &
            & solve_soil
        use catchment_runoff_routing, only: &
            & update_catchment_routing
        use land_types, only: &
            & radiation_inputs, &
            & radiation_fluxes, &
            & evapotranspiration_inputs, &
            & evapotranspiration_context, &
            & interception_solution, &
            & soil_hru_parameters, &
            & soil_inputs, &
            & soil_solution

        implicit none

        type(run_settings), intent(in) :: settings
        type(simulation_clock), intent(inout) :: clock
        type(catchment_geometry), intent(in) :: basin
        type(meteorological_options), intent(in) :: weather_options
        type(atmospheric_forcing), intent(in) :: weather
        type(soil_parameters), intent(in) :: soil_coefficients
        type(vegetation_parameters), intent(in) :: vegetation
        type(catchment_parameters), intent(in) :: catchment_coefficients
        type(soil_state), intent(inout) :: soil_storage
        type(canopy_state), intent(inout) :: canopy
        type(catchment_state), intent(inout) :: stores
        type(river_parameters), intent(in) :: river_coefficients
        type(river_boundaries), intent(in) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(in) :: hydraulics
        type(water_diagnostics), intent(inout) :: diagnostics
        type(output_buffers), intent(inout) :: outputs
        type(evapotranspiration_memory), intent(inout) :: et_memory
        type(radiation_inputs) :: radiation_input
        type(radiation_fluxes) :: radiation_flux
        type(evapotranspiration_inputs) :: et_input
        type(evapotranspiration_context) :: et_context
        type(interception_solution) :: canopy_solution
        type(soil_hru_parameters) :: soil_parameters_hru
        type(soil_inputs) :: soil_input
        type(soil_solution) :: soil_result

        ! Symbols:
        ! i_catch      catchment index [1]
        ! i_hru        HRU index [1]
        ! i_sub        subbasin index [1]
        ! p            precipitation [mm per step]
        ! w            soil-water storage [mm]
        ! wm           maximum soil-water storage [mm]
        ! pa           air pressure [kPa]
        ! ta           air temperature [deg C]
        ! wind         wind speed [m/s]
        ! rh           relative humidity [%]
        ! solar        solar forcing [hours, percent, or MJ/m2/day by option]
        ! t_prev       previous-step air temperature [deg C]
        ! lai          leaf-area index [1]
        ! alb          albedo [1]
        ! z_veg        vegetation height [m]
        ! rs           surface resistance [s/m]
        ! si           interception storage [mm]
        ! lat          catchment latitude [deg]
        ! b            ARNO saturation-curve parameter [1]
        ! k_int        subsurface conductivity [mm/day]
        ! k_bas        groundwater conductivity [mm/day]
        ! lambda       Brooks-Corey pore-size index [1]
        ! cap          capillary flux [mm/day before scaling; mm per step after]
        ! wc           capillary activation fraction [1]
        ! k_inf        saturated floodplain infiltration rate [mm/day]
        ! et_soil      soil evapotranspiration depth [mm per step]
        ! et_int       interception evapotranspiration depth [mm per step]
        ! et_total     total evapotranspiration depth [mm per step]
        ! et_int_pot   potential interception evapotranspiration depth [mm per step]
        ! et_water_pot potential open-water evapotranspiration depth [mm per step]
        ! lambda_e     latent heat [MJ/kg]
        ! r_top        top-of-atmosphere radiation [MJ/m2/day]
        ! r_short      surface shortwave radiation [MJ/m2/day]
        ! d_sup        surface-runoff depth [mm per step]
        ! d_int        subsurface-runoff depth [mm per step]
        ! d_bas        groundwater-runoff depth [mm per step]
        ! d_infil      floodplain-infiltration depth [mm per step]
        ! q_sup        surface-runoff discharge [m3/s]
        ! q_int        subsurface-runoff discharge [m3/s]
        ! q_bas        groundwater-runoff discharge [m3/s]
        ! q_sup_acc    accumulated surface-runoff discharge [m3/s]
        ! q_int_acc    accumulated subsurface-runoff discharge [m3/s]
        ! q_bas_acc    accumulated groundwater-runoff discharge [m3/s]
        ! q_cap_acc    accumulated capillary-flux discharge [m3/s]
        ! hru_pct      HRU percentage [%]
        ! a_flood      current flooded area [km2]
        ! w_mean_acc   weighted soil-water storage [mm]
        ! wm_mean_acc  weighted maximum soil-water storage [mm]
        ! tk_bas       groundwater-reservoir delay [s]
        ! tk_int       subsurface-reservoir delay [s]
        ! tk_sup       surface-reservoir delay [s]
        ! v_bas_next   next groundwater-reservoir volume [m3]
        ! v_int_next   next subsurface-reservoir volume [m3]
        ! v_sup_next   next surface-reservoir volume [m3]
        ! area_catch   catchment area [km2]
        ! linear_storage_total total terrestrial linear-reservoir volume [m3]
        ! rho_w        water density [kg/m3]
        integer(int32) :: i_catch
        integer(int32) :: i_hru
        integer(int32) :: i_sub
        real(real64) :: p
        real(real64) :: w
        real(real64) :: wm
        real(real64) :: pa
        real(real64) :: ta
        real(real64) :: wind
        real(real64) :: rh
        real(real64) :: solar
        real(real64) :: t_prev
        real(real64) :: lai
        real(real64) :: alb
        real(real64) :: z_veg
        real(real64) :: rs
        real(real64) :: si
        real(real64) :: lat
        real(real64) :: b
        real(real64) :: k_int
        real(real64) :: k_bas
        real(real64) :: lambda
        real(real64) :: cap
        real(real64) :: wc
        real(real64) :: k_inf
        real(real64) :: et_soil
        real(real64) :: et_int
        real(real64) :: et_total
        real(real64) :: et_int_pot
        real(real64) :: et_water_pot
        real(real64) :: lambda_e
        real(real64) :: r_top
        real(real64) :: r_short
        real(real64) :: d_sup
        real(real64) :: d_int
        real(real64) :: d_bas
        real(real64) :: d_infil
        real(real64) :: q_sup
        real(real64) :: q_int
        real(real64) :: q_bas
        real(real64) :: q_sup_acc
        real(real64) :: q_int_acc
        real(real64) :: q_bas_acc
        real(real64) :: q_cap_acc
        real(real64) :: hru_pct
        real(real64) :: a_flood
        real(real64) :: w_mean_acc
        real(real64) :: wm_mean_acc
        real(real64) :: area_catch
        real(real64) :: linear_storage_total
        real(real64), parameter :: rho_w = 1000.0

        ! Gets day of the year (day_of_year) for computing radiation
        clock%day_of_year = calculate_integer_julian_day(clock%year, clock%month, clock%day) - &
            & calculate_integer_julian_day(clock%year, 1, 1) + 1

        ! Initialize variables accumulated across HRUs.
        diagnostics%total_water_storage = 0.0
        exchange%floodplain_infiltration = 0.0

        ! Initializes other variables to accumulate (are used to write output files)
        outputs%et_output = 0.0
        outputs%soil_water_output = 0.0
        outputs%interception_et_output = 0.0
        outputs%soil_vegetation_et_output = 0.0
        outputs%open_water_et_output = 0.0
        outputs%interception_storage_output = 0.0
        outputs%capillary_water_output = 0.0
        outputs%catchment_q_output = 0.0
        outputs%water_hru_et_output = 0.0

        ! Catchments loop
        exchange%throughfall = weather%precipitation

        do i_catch = 1, basin%catchment_count

            !Reset Surface, subsurface and groundwater runoff at each unit-catchment loop
            q_sup_acc = 0.0
            q_int_acc = 0.0
            q_bas_acc = 0.0

            if (boundaries%substitution_enabled(i_catch) == 1) cycle

            i_sub = basin%catchment_subbasin(i_catch)

            ! Manual controls for specialized calibration
            if ((i_sub < settings%first_subbasin) .or. (i_sub > settings%last_subbasin)) cycle

            area_catch = basin%catchment_area(i_catch)

            w_mean_acc = 0.0
            wm_mean_acc = 0.0
            q_cap_acc = 0.0

            exchange%open_water_evaporation_q(i_catch) = 0.0
            !Direct evaporation from open waters

            ! HRU loop
            do i_hru = 1, basin%hru_count

                if (basin%hru_percentage(i_catch, i_hru) .lt. 0.0001) then
                    cycle
                end if

                hru_pct = basin%hru_percentage(i_catch, i_hru)
                a_flood = hydraulics%current_flooded_area(i_catch)

                !Temporary variables
                p = weather%precipitation(i_catch)
                w = soil_storage%soil_water_storage(i_catch, i_hru)
                si = canopy%interception_storage(i_catch, i_hru)
                wm = soil_coefficients%max_soil_water_storage(i_sub, i_hru)
                lat = basin%catchment_lat(i_catch)
                pa = weather%air_pressure(i_catch)
                ta = weather%air_temperature(i_catch)
                wind = weather%wind_speed(i_catch)
                rh = weather%relative_humidity(i_catch)
                solar = weather%solar_input(i_catch)
                lambda = soil_coefficients%lambda_brooks_corey(i_sub, i_hru)
                t_prev = weather%previous_air_temperature(i_catch)
                lai = vegetation%leaf_area_index(i_hru, clock%month, basin%climate_region(i_catch))
                alb = vegetation%albedo(i_hru, clock%month, basin%climate_region(i_catch))
                z_veg = vegetation%vegetation_height(i_hru, clock%month, basin%climate_region(i_catch))
                rs = vegetation%surface_resistance(i_hru, clock%month, basin%climate_region(i_catch))
                b = soil_coefficients%b_arno(i_sub, i_hru)
                k_int = soil_coefficients%subsurface_conductivity(i_sub, i_hru)
                k_bas = soil_coefficients%groundwater_conductivity(i_sub, i_hru)
                cap = soil_coefficients%max_capillary_flux(i_sub, i_hru)
                wc = soil_coefficients%capillary_threshold_fraction(i_sub, i_hru)
                k_inf = soil_coefficients%floodplain_infiltration_rate(i_sub, i_hru)
                d_infil = 0.0

                if (ta .lt. -50.0 .or. ta .gt. 50.0) stop 'ERROR AIR TEMP SUB CELULA'
                if (wind .lt. 0.0 .or. wind .gt. 100.) stop 'ERROR WIND SUB CELULA'
                if (rh .lt. 0.0 .or. rh .gt. 100.01) stop 'ERROR UMIDITY SUB CELULA'

                radiation_input = radiation_inputs(solar, ta, t_prev, rh, alb, lat, clock%day_of_year, &
                    & weather_options%use_radiation_timeseries, weather_options%monthly_radiation_option)
                radiation_flux = compute_net_radiation(radiation_input)
                lambda_e = radiation_flux%latent_heat
                r_top = radiation_flux%top_radiation
                r_short = radiation_flux%shortwave_radiation
                et_input = evapotranspiration_inputs(w, wm, pa, ta, wind, z_veg, rs)
                et_context = prepare_evapotranspiration(settings%et_method, et_input, radiation_flux, &
                    & settings%model_timestep, et_memory)
                et_memory%resistance_factor = et_context%next_resistance_factor
                canopy_solution = solve_interception(si, p, lai, et_context%wet_canopy_demand, settings%model_timestep)
                p = canopy_solution%throughfall
                si = canopy_solution%water
                et_int = canopy_solution%evaporation
                et_int_pot = et_context%wet_canopy_demand
                et_water_pot = et_context%open_water_demand
                et_soil = compute_soil_et(settings%et_method, et_context, canopy_solution%remaining_energy_fraction)
                et_total = et_soil + et_int

                if (wm .gt. 0.001) then
                    soil_parameters_hru = soil_hru_parameters(wm, b, k_int, k_bas, lambda, cap, wc, k_inf)
                    soil_input = soil_inputs(p, et_soil, a_flood, area_catch, settings%model_timestep, &
                        & river_coefficients%routing_method(i_catch))
                    soil_result = solve_soil(settings%soil_method, w, soil_parameters_hru, soil_input)
                    w = soil_result%water
                    et_soil = soil_result%fluxes%actual_et
                    d_sup = soil_result%fluxes%surface_runoff
                    d_int = soil_result%fluxes%subsurface_drainage
                    d_bas = soil_result%fluxes%groundwater_drainage
                    cap = soil_result%fluxes%capillary_rise
                    d_infil = soil_result%fluxes%floodplain_infiltration
                    et_total = et_soil + et_int
                else
                    if (river_coefficients%routing_method(i_catch) == 0) then
                        ! if open water (max_soil_water_storage=0.0), surface flow equals
                        ! interception
                        d_sup = p
                        d_int = 0.0
                        d_bas = 0.0
                        cap = 0.0
                        exchange%open_water_evaporation_q(i_catch) = (et_water_pot*1000.*area_catch*(hru_pct/100.))/ &
                            & settings%model_timestep
                        !Direct evaporation from open waters in m3/s
                    else
                        ! Considers evaporation in floodplain water
                        d_sup = p
                        d_int = 0.0
                        d_bas = 0.0
                        cap = 0.0
                        exchange%open_water_evaporation_q(i_catch) = et_water_pot
                    end if
                    et_total = et_int_pot
                end if

                diagnostics%evapotranspiration(i_catch, i_hru) = et_total

                soil_storage%soil_water_storage(i_catch, i_hru) = w
                canopy%interception_storage(i_catch, i_hru) = si
                soil_storage%capillary_flux(i_catch, i_hru) = cap

                !HRU area  fraction
                w_mean_acc = w_mean_acc + w*(hru_pct/100.)
                !Average Water Soil-Storage in catchment
                wm_mean_acc = wm_mean_acc + wm*(hru_pct/100.)
                !Average max_soil_water_storage in the catchment

                !Flow to linear reservoirs
                q_sup = ((d_sup*1000.)*area_catch*(hru_pct/100.))/(settings%model_timestep)
                q_int = ((d_int*1000.)*area_catch*(hru_pct/100.))/(settings%model_timestep)
                q_bas = ((d_bas*1000.)*area_catch*(hru_pct/100.))/(settings%model_timestep)

                !Accumulate generated Runoff (m³/s)
                q_sup_acc = q_sup_acc + q_sup
                q_int_acc = q_int_acc + q_int
                q_bas_acc = q_bas_acc + q_bas

                !Storing evapotranspiration
                outputs%et_output(i_catch) = outputs%et_output(i_catch) + (et_soil + et_int)*(hru_pct/100.)
                outputs%interception_et_output(i_catch) = outputs%interception_et_output(i_catch) + et_int*(hru_pct/100.)
                outputs%soil_vegetation_et_output(i_catch) = outputs%soil_vegetation_et_output(i_catch) + et_soil*(hru_pct/100.)

                if (river_coefficients%routing_method(i_catch) == 1) then
                    !Summing infiltration for continuity equation
                    exchange%floodplain_infiltration(i_catch) = exchange%floodplain_infiltration(i_catch) + d_infil*hru_pct/100.* &
                        & area_catch/a_flood
                    !CEAA infilt
                end if

                ! Capillary flux converts from mm per model timestep to m3/s.
                q_cap_acc = q_cap_acc + (hru_pct/100.)*(cap*1000.*area_catch)/(settings%model_timestep)

                ! Updates linear reservoir volumes(m3)
                stores%groundwater_storage(i_catch) = stores%groundwater_storage(i_catch) + q_bas*settings%model_timestep
                stores%subsurface_storage(i_catch) = stores%subsurface_storage(i_catch) + q_int*settings%model_timestep
                stores%surface_storage(i_catch) = stores%surface_storage(i_catch) + q_sup*settings%model_timestep

                ! Updates Terrestrial Water Storage (mm)
                diagnostics%total_water_storage(i_catch) = diagnostics%total_water_storage(i_catch) + (si + w)*(hru_pct/100.0)
                ! VAS - GRACE

                ! Storages
                outputs%soil_water_output(i_catch) = outputs%soil_water_output(i_catch) + w*(hru_pct/100.0)
                outputs%interception_storage_output(i_catch) = outputs%interception_storage_output(i_catch) + si*(hru_pct/100.0)

            end do
            ! end HRU loop

            ! Takes water from groundwater reservoir by Capillary flux
            ! Check Negative volumes after retrieving water from groundwater reservoir
            if (stores%groundwater_storage(i_catch) - q_cap_acc*settings%model_timestep < 0.0) then
                write (*, *) 'Capillarity very high! Vbas went dry. Please check CAP and WC.'
            end if
            stores%groundwater_storage(i_catch) = max(stores%groundwater_storage(i_catch) - q_cap_acc*settings%model_timestep, 0.0)
            ! Update volumes. Fernando & Paulo fixed in 25/01/2013 - limit negative volume in
            ! linear reservoir. FMF

            ! Calculate soil moisture as saturation degree
            ! (soil_water_storage/max_soil_water_storage weighted by HRU) !ASF 2020
            outputs%soil_saturation_output(i_catch) = w_mean_acc/wm_mean_acc

            call update_catchment_routing( &
                & settings, &
                & catchment_coefficients, &
                & stores, &
                & exchange, &
                & river_coefficients%routing_method(i_catch), &
                & i_catch, &
                & i_sub)

            ! Calculates evapotranspiration indicators
            ! Evaporation from open water
            exchange%potential_open_water_et(i_catch) = et_water_pot
            ! mm per model timestep.
            ! Potential ET using all energy at the top of the atmosphere.
            exchange%potential_top_radiation_et(i_catch) = 1000.*r_top/(rho_w*lambda_e)
            ! Potential ET using shortwave radiation at the terrestrial surface.
            exchange%potential_surface_radiation_et(i_catch) = 1000.*r_short/(rho_w*lambda_e)
            ! VAS (30/09/2016)= Precipitation must be corrected (i.e. considering interception)
            ! for floodplain vertical balance in flood continuity eq.
            exchange%throughfall(i_catch) = p

            !Updating Terrestrial Water Storage with Linear reservoirs (mm)
            linear_storage_total = stores%groundwater_storage(i_catch) + stores%subsurface_storage(i_catch) + &
                & stores%surface_storage(i_catch)
            diagnostics%total_water_storage(i_catch) = diagnostics%total_water_storage(i_catch) + linear_storage_total/ &
                & (area_catch*1000.0)
            ! VAS - GRACE

            outputs%groundwater_storage_depth_output(i_catch) = stores%groundwater_storage(i_catch)/(area_catch*1000.0)
            outputs%subsurface_storage_depth_output(i_catch) = stores%subsurface_storage(i_catch)/(area_catch*1000.0)
            outputs%surface_storage_depth_output(i_catch) = stores%surface_storage(i_catch)/(area_catch*1000.0)

            !Changed to runoff aggregated
            outputs%groundwater_runoff_depth_output(i_catch) = (q_bas_acc/(area_catch*1000.0))*settings%model_timestep
            outputs%subsurface_runoff_depth_output(i_catch) = (q_int_acc/(area_catch*1000.0))*settings%model_timestep
            outputs%surface_runoff_depth_output(i_catch) = (q_sup_acc/(area_catch*1000.0))*settings%model_timestep

        end do
        !End catchment loop

79      format(i5, 12f6.1)
        return
    end subroutine advance_land

end module land_step
