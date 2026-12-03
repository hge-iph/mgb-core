module catchment_balance

    use, intrinsic :: iso_fortran_env, only: int32, real64
    implicit none
    private
    public :: calculate_catchment_time_of_concentration, initialize_catchment, update_catchment

contains

    subroutine initialize_catchment
        use config, only: &
            & catchment_count, &
            & hru_count, &
            & initial_soil_water_fraction
        use state, only: et_resistance_factor
        use forcing, only: air_temperature
        use attributes, only: &
            & catchment_area, &
            & catchment_subbasin
        use parameters, only: &
            & time_of_concentration, &
            & groundwater_routing_coefficient, &
            & max_soil_water_storage, &
            & specific_baseflow, &
            & subsurface_routing_coefficient, &
            & surface_routing_coefficient
        use state, only: &
            & groundwater_q, &
            & groundwater_storage, &
            & interception_storage, &
            & soil_water_storage, &
            & subsurface_q, &
            & subsurface_storage, &
            & surface_q, &
            & surface_storage

        implicit none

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

        et_resistance_factor = 0.0
        interception_storage = 0.0
        do i_catch = 1, catchment_count
            i_sub = catchment_subbasin(i_catch)
            do i_hru = 1, hru_count
                soil_water_storage(i_catch, i_hru) = max_soil_water_storage(i_sub, i_hru)*initial_soil_water_fraction
            end do
        end do
        do i_catch = 1, catchment_count
            i_sub = catchment_subbasin(i_catch)
            v_bas = specific_baseflow(i_sub)*catchment_area(i_catch)
            v_bas = v_bas*groundwater_routing_coefficient(i_sub)
            groundwater_storage(i_catch) = v_bas*3600.
            subsurface_storage(i_catch) = 0.0
            surface_storage(i_catch) = 0.0
        end do
        do i_catch = 1, catchment_count
            i_sub = catchment_subbasin(i_catch)
            tk_bas = groundwater_routing_coefficient(i_sub)*3600.
            groundwater_q(i_catch) = groundwater_storage(i_catch)/tk_bas
            tk_int = subsurface_routing_coefficient(i_sub)*time_of_concentration(i_catch)
            subsurface_q(i_catch) = subsurface_storage(i_catch)/tk_int
            tk_sup = surface_routing_coefficient(i_sub)*time_of_concentration(i_catch)
            surface_q(i_catch) = surface_storage(i_catch)/tk_sup
        end do
        air_temperature = 20.0
    end subroutine initialize_catchment

    subroutine calculate_catchment_time_of_concentration
        use config, only: catchment_count
        use attributes, only: &
            & longest_reach_length, &
            & longest_reach_slope
        use parameters, only: time_of_concentration

        implicit none
        ! Symbols:
        ! i_catch catchment index [1]
        ! l_reach longest reach length [km]
        ! dh      reach elevation difference [m]
        integer(int32) :: i_catch
        real(real64) :: l_reach
        real(real64) :: dh

        ! Calculates Time of Concentration (i.e. time of travel) for Catchment
        do i_catch = 1, catchment_count
            l_reach = longest_reach_length(i_catch)
            dh = longest_reach_slope(i_catch)*longest_reach_length(i_catch)
            time_of_concentration(i_catch) = 3600.*((0.868*l_reach**3.0)/dh)**0.385
        end do

        return
    end

    subroutine update_catchment
        use radiation, only: calculate_net_radiation
        use surface_evapotranspiration, only: calculate_et_demand
        use interception, only: update_interception
        use soil_water_balance, only: update_soil_water_balance
        use open_water, only: update_open_water
        use runoff_routing, only: route_catchment_runoff
        use state, only: throughfall
        use date_time, only: calculate_integer_julian_day
        use config, only: &
            & catchment_count, &
            & first_subbasin, &
            & hru_count, &
            & last_subbasin, &
            & model_timestep, &
            & routing_method, &
            & substitution_enabled
        use forcing, only: &
            & air_pressure, &
            & air_temperature, &
            & precipitation, &
            & previous_air_temperature, &
            & relative_humidity, &
            & solar_input, &
            & wind_speed
        use attributes, only: &
            & catchment_area, &
            & catchment_subbasin, &
            & catchment_lat, &
            & climate_region, &
            & hru_percentage
        use parameters, only: &
            & albedo, &
            & leaf_area_index, &
            & max_soil_water_storage, &
            & surface_resistance, &
            & vegetation_height
        use state, only: &
            & capillary_flux, &
            & capillary_water_output, &
            & catchment_q_output, &
            & current_flooded_area, &
            & day, &
            & day_of_year, &
            & evapotranspiration, &
            & interception_storage, &
            & open_water_evaporation_q, &
            & potential_open_water_et, &
            & potential_surface_radiation_et, &
            & potential_top_radiation_et, &
            & floodplain_infiltration, &
            & groundwater_storage, &
            & soil_water_storage, &
            & subsurface_storage, &
            & surface_storage, &
            & total_water_storage, &
            & month, &
            & year, &
            & et_output, &
            & groundwater_runoff_depth_output, &
            & groundwater_storage_depth_output, &
            & interception_et_output, &
            & interception_storage_output, &
            & open_water_et_output, &
            & soil_saturation_output, &
            & soil_vegetation_et_output, &
            & soil_water_output, &
            & subsurface_runoff_depth_output, &
            & subsurface_storage_depth_output, &
            & surface_runoff_depth_output, &
            & surface_storage_depth_output, &
            & water_hru_et_output

        implicit none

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
        ! cap          capillary flux [mm/day before scaling; mm per step after]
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
        real(real64) :: cap
        real(real64) :: et_soil
        real(real64) :: et_int
        real(real64) :: et_total
        real(real64) :: et_int_pot
        real(real64) :: et_water_pot
        real(real64) :: lambda_e
        real(real64) :: r_top
        real(real64) :: r_short
        real(real64) :: r_net
        real(real64) :: e_a
        real(real64) :: e_s
        real(real64) :: f_et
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
        day_of_year = calculate_integer_julian_day(year, month, day) - calculate_integer_julian_day(year, 1, 1) + 1

        ! Initialize variables accumulated across HRUs.
        total_water_storage = 0.0
        floodplain_infiltration = 0.0

        ! Initializes other variables to accumulate (are used to write output files)
        et_output = 0.0
        soil_water_output = 0.0
        interception_et_output = 0.0
        soil_vegetation_et_output = 0.0
        open_water_et_output = 0.0
        interception_storage_output = 0.0
        capillary_water_output = 0.0
        catchment_q_output = 0.0
        water_hru_et_output = 0.0

        throughfall = precipitation
        ! Catchments loop
        do i_catch = 1, catchment_count

            !Reset Surface, subsurface and groundwater runoff at each unit-catchment loop
            q_sup_acc = 0.0
            q_int_acc = 0.0
            q_bas_acc = 0.0

            if (substitution_enabled(i_catch) == 1) cycle

            i_sub = catchment_subbasin(i_catch)

            ! Manual controls for specialized calibration
            if ((i_sub < first_subbasin) .or. (i_sub > last_subbasin)) cycle

            area_catch = catchment_area(i_catch)

            w_mean_acc = 0.0
            wm_mean_acc = 0.0
            q_cap_acc = 0.0

            open_water_evaporation_q(i_catch) = 0.0
            !Direct evaporation from open waters

            ! HRU loop
            do i_hru = 1, hru_count

                if (hru_percentage(i_catch, i_hru) .lt. 0.0001) then
                    cycle
                end if

                hru_pct = hru_percentage(i_catch, i_hru)
                a_flood = current_flooded_area(i_catch)

                !Temporary variables
                p = precipitation(i_catch)
                w = soil_water_storage(i_catch, i_hru)
                wm = max_soil_water_storage(i_sub, i_hru)
                lat = catchment_lat(i_catch)
                pa = air_pressure(i_catch)
                ta = air_temperature(i_catch)
                wind = wind_speed(i_catch)
                rh = relative_humidity(i_catch)
                solar = solar_input(i_catch)
                t_prev = previous_air_temperature(i_catch)
                lai = leaf_area_index(i_hru, month, climate_region(i_catch))
                alb = albedo(i_hru, month, climate_region(i_catch))
                z_veg = vegetation_height(i_hru, month, climate_region(i_catch))
                rs = surface_resistance(i_hru, month, climate_region(i_catch))
                d_infil = 0.0

                if (ta .lt. -50.0 .or. ta .gt. 50.0) stop 'ERROR AIR TEMP SUB CELULA'
                if (wind .lt. 0.0 .or. wind .gt. 100.) stop 'ERROR WIND SUB CELULA'
                if (rh .lt. 0.0 .or. rh .gt. 100.01) stop 'ERROR UMIDITY SUB CELULA'

                call calculate_net_radiation( &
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
                    & e_s)
                call calculate_et_demand( &
                    & w, &
                    & wm, &
                    & pa, &
                    & ta, &
                    & wind, &
                    & z_veg, &
                    & rs, &
                    & lambda_e, &
                    & r_net, &
                    & e_a, &
                    & e_s, &
                    & et_int_pot, &
                    & et_water_pot, &
                    & et_soil)
                call update_interception( &
                    & p, &
                    & i_catch, &
                    & i_hru, &
                    & lai, &
                    & et_int_pot, &
                    & et_int, &
                    & f_et)
                et_soil = f_et*et_soil
                et_total = et_soil + et_int
                ! Soil water balance
                if (wm .gt. 0.001) then
                    call update_soil_water_balance( &
                        & i_catch, &
                        & i_sub, &
                        & i_hru, &
                        & p, &
                        & et_soil, &
                        & d_sup, &
                        & d_int, &
                        & d_bas, &
                        & cap, &
                        & d_infil)
                    w = soil_water_storage(i_catch, i_hru)
                    et_total = et_soil + et_int
                else
                    call update_open_water( &
                        & routing_method(i_catch), &
                        & p, &
                        & et_water_pot, &
                        & area_catch, &
                        & hru_pct, &
                        & model_timestep, &
                        & d_sup, &
                        & d_int, &
                        & d_bas, &
                        & cap, &
                        & open_water_evaporation_q(i_catch))
                    et_total = et_int_pot
                end if

                evapotranspiration(i_catch, i_hru) = et_total

                si = interception_storage(i_catch, i_hru)
                capillary_flux(i_catch, i_hru) = cap

                !HRU area  fraction
                w_mean_acc = w_mean_acc + w*(hru_pct/100.)
                !Average Water Soil-Storage in catchment
                wm_mean_acc = wm_mean_acc + wm*(hru_pct/100.)
                !Average max_soil_water_storage in the catchment

                !Flow to linear reservoirs
                q_sup = ((d_sup*1000.)*area_catch*(hru_pct/100.))/(model_timestep)
                q_int = ((d_int*1000.)*area_catch*(hru_pct/100.))/(model_timestep)
                q_bas = ((d_bas*1000.)*area_catch*(hru_pct/100.))/(model_timestep)

                !Accumulate generated Runoff (m³/s)
                q_sup_acc = q_sup_acc + q_sup
                q_int_acc = q_int_acc + q_int
                q_bas_acc = q_bas_acc + q_bas

                !Storing evapotranspiration
                et_output(i_catch) = et_output(i_catch) + (et_soil + et_int)*(hru_pct/100.)
                interception_et_output(i_catch) = interception_et_output(i_catch) + et_int*(hru_pct/100.)
                soil_vegetation_et_output(i_catch) = soil_vegetation_et_output(i_catch) + et_soil*(hru_pct/100.)

                if (routing_method(i_catch) == 1) then
                    !Summing infiltration for continuity equation
                    floodplain_infiltration(i_catch) = floodplain_infiltration(i_catch) + d_infil*hru_pct/100.*area_catch/a_flood
                    !CEAA infilt
                end if

                ! Capillary flux converts from mm per model timestep to m3/s.
                q_cap_acc = q_cap_acc + (hru_pct/100.)*(cap*1000.*area_catch)/(model_timestep)

                ! Updates linear reservoir volumes(m3)
                groundwater_storage(i_catch) = groundwater_storage(i_catch) + q_bas*model_timestep
                subsurface_storage(i_catch) = subsurface_storage(i_catch) + q_int*model_timestep
                surface_storage(i_catch) = surface_storage(i_catch) + q_sup*model_timestep

                ! Updates Terrestrial Water Storage (mm)
                total_water_storage(i_catch) = total_water_storage(i_catch) + (si + w)*(hru_pct/100.0)
                ! VAS - GRACE

                ! Storages
                soil_water_output(i_catch) = soil_water_output(i_catch) + w*(hru_pct/100.0)
                interception_storage_output(i_catch) = interception_storage_output(i_catch) + si*(hru_pct/100.0)

            end do
            ! end HRU loop

            call route_catchment_runoff( &
                & i_catch, &
                & i_sub, &
                & q_cap_acc)
            soil_saturation_output(i_catch) = w_mean_acc/wm_mean_acc

            ! Calculates evapotranspiration indicators
            ! Evaporation from open water
            potential_open_water_et(i_catch) = et_water_pot
            ! mm per model timestep.
            ! Potential ET using all energy at the top of the atmosphere.
            potential_top_radiation_et(i_catch) = 1000.*r_top/(rho_w*lambda_e)
            ! Potential ET using shortwave radiation at the terrestrial surface.
            potential_surface_radiation_et(i_catch) = 1000.*r_short/(rho_w*lambda_e)
            ! Floodplain continuity uses throughfall from the last active HRU.
            throughfall(i_catch) = p

            !Updating Terrestrial Water Storage with Linear reservoirs (mm)
            linear_storage_total = groundwater_storage(i_catch) + subsurface_storage(i_catch) + surface_storage(i_catch)
            total_water_storage(i_catch) = total_water_storage(i_catch) + linear_storage_total/(area_catch*1000.0)
            ! VAS - GRACE

            groundwater_storage_depth_output(i_catch) = groundwater_storage(i_catch)/(area_catch*1000.0)
            subsurface_storage_depth_output(i_catch) = subsurface_storage(i_catch)/(area_catch*1000.0)
            surface_storage_depth_output(i_catch) = surface_storage(i_catch)/(area_catch*1000.0)

            !Changed to runoff aggregated
            groundwater_runoff_depth_output(i_catch) = (q_bas_acc/(area_catch*1000.0))*model_timestep
            subsurface_runoff_depth_output(i_catch) = (q_int_acc/(area_catch*1000.0))*model_timestep
            surface_runoff_depth_output(i_catch) = (q_sup_acc/(area_catch*1000.0))*model_timestep

        end do
        !End catchment loop

79      format(i5, 12f6.1)
        return
    end subroutine update_catchment

end module catchment_balance
