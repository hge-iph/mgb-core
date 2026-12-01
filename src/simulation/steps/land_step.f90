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
        & exchange, &
        & initial_fraction)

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

        real(real32), intent(in) :: initial_fraction

        integer(int32) :: i_catch    ! catchment index [1]
        integer(int32) :: i_hru      ! HRU index [1]
        integer(int32) :: i_sub      ! subbasin index [1]
        integer(int32) :: tk_bas     ! groundwater-reservoir delay [s]
        integer(int32) :: tk_int     ! subsurface-reservoir delay [s]
        integer(int32) :: tk_sup     ! surface-reservoir delay [s]
        real(real64) :: v_bas        ! initial groundwater-reservoir volume [m3]

        associate ( &
            & si => canopy%interception_storage, &    ! interception storage [mm]
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & sub_of_catch => basin%catchment_subbasin, &
            & n_hru => basin%hru_count, &            ! hru count [1]
            & a_catch => basin%catchment_area, &     ! catchment area [km2]
            & w_soil => soil_storage%soil_water_storage, &    ! soil water storage [mm]
            & wm_soil => soil_coefficients%max_soil_water_storage, &    ! max soil water storage [mm]
            & q_bas_spec => catchment_coefficients%specific_baseflow, &                   ! specific baseflow [m3/s/km2]
            & k_bas_route => catchment_coefficients%groundwater_routing_coefficient, &    ! groundwater routing coefficient [h]
            & k_int_route => catchment_coefficients%subsurface_routing_coefficient, &     ! subsurface routing coefficient [1]
            & t_conc => catchment_coefficients%time_of_concentration, &                   ! time of concentration [s]
            & k_sup_route => catchment_coefficients%surface_routing_coefficient, &        ! surface routing coefficient [1]
            & v_bas_all => stores%groundwater_storage, &    ! groundwater storage [m3]
            & v_int => stores%subsurface_storage, &         ! subsurface storage [m3]
            & v_sup => stores%surface_storage, &            ! surface storage [m3]
            & q_bas => exchange%groundwater_q, &    ! groundwater discharge [m3/s]
            & q_int => exchange%subsurface_q, &     ! subsurface discharge [m3/s]
            & q_sup => exchange%surface_q, &        ! surface discharge [m3/s]
            & t_air => weather%air_temperature)    ! air temperature [deg C]

            si = 0.0
            do i_catch = 1, n_catch
                i_sub = sub_of_catch(i_catch)
                do i_hru = 1, n_hru
                    w_soil(i_catch, i_hru) = wm_soil(i_sub, i_hru)*initial_fraction
                end do
            end do
            do i_catch = 1, n_catch
                i_sub = sub_of_catch(i_catch)
                v_bas = q_bas_spec(i_sub)*a_catch(i_catch)
                v_bas = v_bas*k_bas_route(i_sub)
                v_bas_all(i_catch) = v_bas*3600.
                v_int(i_catch) = 0.0
                v_sup(i_catch) = 0.0
            end do
            do i_catch = 1, n_catch
                i_sub = sub_of_catch(i_catch)
                tk_bas = k_bas_route(i_sub)*3600.
                q_bas(i_catch) = v_bas_all(i_catch)/tk_bas
                tk_int = k_int_route(i_sub)*t_conc(i_catch)
                q_int(i_catch) = v_int(i_catch)/tk_int
                tk_sup = k_sup_route(i_sub)*t_conc(i_catch)
                q_sup(i_catch) = v_sup(i_catch)/tk_sup
            end do
            t_air = 20.0
        end associate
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
        & routing_method, &
        & substitution_enabled, &
        & exchange, &
        & flooded_area, &
        & diagnostics, &
        & et_memory)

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
            & land_river_exchange
        use diagnostics_types, only: &
            & water_diagnostics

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
        type(simulation_clock), intent(in) :: clock
        type(catchment_geometry), intent(in) :: basin
        type(meteorological_options), intent(in) :: weather_options
        type(atmospheric_forcing), intent(in) :: weather
        type(soil_parameters), intent(in) :: soil_coefficients
        type(vegetation_parameters), intent(in) :: vegetation
        type(catchment_parameters), intent(in) :: catchment_coefficients
        type(soil_state), intent(inout) :: soil_storage
        type(canopy_state), intent(inout) :: canopy
        type(catchment_state), intent(inout) :: stores
        integer(int32), intent(in) :: routing_method(:)
        integer(int32), intent(in) :: substitution_enabled(:)
        type(land_river_exchange), intent(inout) :: exchange
        real(real64), intent(in) :: flooded_area(:)
        type(water_diagnostics), intent(inout) :: diagnostics
        type(evapotranspiration_memory), intent(inout) :: et_memory
        type(radiation_inputs) :: radiation_input
        type(radiation_fluxes) :: radiation_flux
        type(evapotranspiration_inputs) :: et_input
        type(evapotranspiration_context) :: et_context
        type(interception_solution) :: canopy_solution
        type(soil_hru_parameters) :: soil_parameters_hru
        type(soil_inputs) :: soil_input
        type(soil_solution) :: soil_result

        ! area_catch   catchment area [km2]
        ! linear_storage_total total terrestrial linear-reservoir volume [m3]
        ! rho_w        water density [kg/m3]
        integer(int32) :: i_catch       ! catchment index [1]
        integer(int32) :: i_hru         ! HRU index [1]
        integer(int32) :: i_sub         ! subbasin index [1]
        real(real64) :: p               ! precipitation [mm per step]
        real(real64) :: w               ! soil-water storage [mm]
        real(real64) :: wm              ! maximum soil-water storage [mm]
        real(real64) :: pa              ! air pressure [kPa]
        real(real64) :: ta              ! air temperature [deg C]
        real(real64) :: wind            ! wind speed [m/s]
        real(real64) :: rh              ! relative humidity [%]
        real(real64) :: solar           ! solar forcing [hours, percent, or MJ/m2/day by option]
        real(real64) :: t_prev          ! previous-step air temperature [deg C]
        real(real64) :: lai             ! leaf-area index [1]
        real(real64) :: alb             ! albedo [1]
        real(real64) :: z_veg           ! vegetation height [m]
        real(real64) :: rs              ! surface resistance [s/m]
        real(real64) :: si              ! interception storage [mm]
        real(real64) :: lat             ! catchment latitude [deg]
        real(real64) :: b               ! ARNO saturation-curve parameter [1]
        real(real64) :: k_int           ! subsurface conductivity [mm/day]
        real(real64) :: k_bas           ! groundwater conductivity [mm/day]
        real(real64) :: lambda          ! Brooks-Corey pore-size index [1]
        real(real64) :: cap             ! capillary flux [mm/day before scaling; mm per step after]
        real(real64) :: wc              ! capillary activation fraction [1]
        real(real64) :: k_inf           ! saturated floodplain infiltration rate [mm/day]
        real(real64) :: et_soil         ! soil evapotranspiration depth [mm per step]
        real(real64) :: et_int          ! interception evapotranspiration depth [mm per step]
        real(real64) :: et_total        ! total evapotranspiration depth [mm per step]
        real(real64) :: et_int_pot      ! potential interception evapotranspiration depth [mm per step]
        real(real64) :: et_water_pot    ! potential open-water evapotranspiration depth [mm per step]
        real(real64) :: lambda_e        ! latent heat [MJ/kg]
        real(real64) :: r_top           ! top-of-atmosphere radiation [MJ/m2/day]
        real(real64) :: r_short         ! surface shortwave radiation [MJ/m2/day]
        real(real64) :: d_sup           ! surface-runoff depth [mm per step]
        real(real64) :: d_int           ! subsurface-runoff depth [mm per step]
        real(real64) :: d_bas           ! groundwater-runoff depth [mm per step]
        real(real64) :: d_infil         ! floodplain-infiltration depth [mm per step]
        real(real64) :: q_sup           ! surface-runoff discharge [m3/s]
        real(real64) :: q_int           ! subsurface-runoff discharge [m3/s]
        real(real64) :: q_bas           ! groundwater-runoff discharge [m3/s]
        real(real64) :: q_sup_acc       ! accumulated surface-runoff discharge [m3/s]
        real(real64) :: q_int_acc       ! accumulated subsurface-runoff discharge [m3/s]
        real(real64) :: q_bas_acc       ! accumulated groundwater-runoff discharge [m3/s]
        real(real64) :: q_cap_acc       ! accumulated capillary-flux discharge [m3/s]
        real(real64) :: hru_pct         ! HRU percentage [%]
        real(real64) :: a_flood         ! current flooded area [km2]
        real(real64) :: w_mean_acc      ! weighted soil-water storage [mm]
        real(real64) :: wm_mean_acc     ! weighted maximum soil-water storage [mm]
        real(real64) :: area_catch
        real(real64) :: linear_storage_total
        real(real64), parameter :: rho_w = 1000.0

        ! Qualified timestep references retain the validated ifx output bytes.
        associate ( &
            & w_total => diagnostics%total_water_storage, &                  ! total water storage [mm]
            & et_mean => diagnostics%et%total, &                             ! total ET [mm/step]
            & w_mean => diagnostics%land%soil_water, &                       ! soil water [mm]
            & et_canopy_mean => diagnostics%et%interception, &               ! canopy evaporation [mm/step]
            & et_soil_mean => diagnostics%et%soil_vegetation, &              ! soil and vegetation ET [mm/step]
            & et_water_mean => diagnostics%et%open_water, &                  ! open-water evaporation [mm/step]
            & si_mean => diagnostics%land%interception_storage, &            ! interception storage [mm]
            & cap_mean => diagnostics%land%capillary_water, &                ! capillary water [mm]
            & et_hru_mean => diagnostics%et%water_hru, &                     ! water-HRU evaporation [mm/step]
            & et_hru => diagnostics%evapotranspiration, &                    ! evapotranspiration [mm/step]
            & sat_mean => diagnostics%land%soil_saturation, &                ! soil saturation [1]
            & w_bas_mean => diagnostics%land%groundwater_storage_depth, &    ! groundwater storage depth [mm]
            & w_int_mean => diagnostics%land%subsurface_storage_depth, &     ! subsurface storage depth [mm]
            & w_sup_mean => diagnostics%land%surface_storage_depth, &        ! surface storage depth [mm]
            & d_bas_mean => diagnostics%land%groundwater_runoff_depth, &     ! groundwater runoff depth [mm/step]
            & d_int_mean => diagnostics%land%subsurface_runoff_depth, &      ! subsurface runoff depth [mm/step]
            & d_sup_mean => diagnostics%land%surface_runoff_depth, &         ! surface runoff depth [mm/step]
            & d_flood => exchange%floodplain_infiltration, &    ! floodplain infiltration [mm/step]
            & p_through => exchange%throughfall, &              ! throughfall [mm/step]
            & q_evap => exchange%open_water_evaporation_q, &    ! open water evaporation discharge [m3/s]
            & et_water_pot_all => exchange%potential_open_water_et, &
            & et_top_pot => exchange%potential_top_radiation_et, &
            & et_short_pot => exchange%potential_surface_radiation_et, &
            & p_rain => weather%precipitation, &                   ! precipitation [mm/step]
            & p_air => weather%air_pressure, &                     ! air pressure [kPa]
            & t_air => weather%air_temperature, &                  ! air temperature [deg C]
            & u_air => weather%wind_speed, &                       ! wind speed [m/s]
            & rh_air => weather%relative_humidity, &               ! relative humidity [%]
            & solar_all => weather%solar_input, &                  ! solar forcing [h, %, or MJ/m2/day]
            & t_air_prev => weather%previous_air_temperature, &    ! previous air temperature [deg C]
            & n_catch => basin%catchment_count, &       ! catchment count [1]
            & sub_of_catch => basin%catchment_subbasin, &
            & a_catch => basin%catchment_area, &        ! catchment area [km2]
            & n_hru => basin%hru_count, &               ! hru count [1]
            & hru_pct_all => basin%hru_percentage, &    ! hru percentage [%]
            & lat_all => basin%catchment_lat, &         ! catchment lat [deg]
            & climate_id => basin%climate_region, &
            & sub_first => settings%first_subbasin, &
            & sub_last => settings%last_subbasin, &
            & et_model => settings%et_method, &
            & soil_model => settings%soil_method, &
            & w_soil => soil_storage%soil_water_storage, &    ! soil water storage [mm]
            & cap_flux => soil_storage%capillary_flux, &      ! capillary flux [mm/step]
            & si_all => canopy%interception_storage, &    ! interception storage [mm]
            & wm_soil => soil_coefficients%max_soil_water_storage, &           ! max soil water storage [mm]
            & lambda_soil => soil_coefficients%lambda_brooks_corey, &
            & b_soil => soil_coefficients%b_arno, &
            & k_int_all => soil_coefficients%subsurface_conductivity, &        ! subsurface conductivity [mm/day]
            & k_bas_all => soil_coefficients%groundwater_conductivity, &       ! groundwater conductivity [mm/day]
            & cap_max => soil_coefficients%max_capillary_flux, &               ! max capillary flux [mm/day]
            & cap_frac => soil_coefficients%capillary_threshold_fraction, &    ! capillary threshold fraction [1]
            & k_flood => soil_coefficients%floodplain_infiltration_rate, &     ! floodplain infiltration rate [mm/day]
            & lai_all => vegetation%leaf_area_index, &        ! leaf area index [1]
            & alb_all => vegetation%albedo, &                 ! albedo [1]
            & z_veg_all => vegetation%vegetation_height, &    ! vegetation height [m]
            & rs_all => vegetation%surface_resistance, &      ! surface resistance [s/m]
            & month => clock%month, &
            & doy => clock%day_of_year, &    ! day of year [1]
            & use_rad_series => weather_options%use_radiation_timeseries, &
            & rad_option => weather_options%monthly_radiation_option, &
            & lambda_rad => radiation_flux%latent_heat, &             ! latent heat [MJ/kg]
            & r_top_out => radiation_flux%top_radiation, &            ! top radiation [MJ/m2/day]
            & r_short_out => radiation_flux%shortwave_radiation, &    ! shortwave radiation [MJ/m2/day]
            & f_rs_saved => et_memory%resistance_factor, &    ! resistance factor [1]
            & f_rs_next => et_context%next_resistance_factor, &     ! next resistance factor [1]
            & et_canopy_pot => et_context%wet_canopy_demand, &      ! wet canopy demand [mm/step]
            & et_water_pot_in => et_context%open_water_demand, &    ! open water demand [mm/step]
            & p_canopy => canopy_solution%throughfall, &                  ! throughfall [mm/step]
            & si_next => canopy_solution%water, &                         ! water [mm]
            & et_canopy => canopy_solution%evaporation, &                 ! evaporation [mm/step]
            & f_energy => canopy_solution%remaining_energy_fraction, &    ! remaining energy fraction [1]
            & use_dry_fix => soil_result%dry_fallback, &
            & w_next => soil_result%water, &                                  ! water [mm]
            & et_actual => soil_result%fluxes%actual_et, &                    ! actual et [mm/step]
            & d_sup_out => soil_result%fluxes%surface_runoff, &               ! surface runoff [mm/step]
            & d_int_out => soil_result%fluxes%subsurface_drainage, &          ! subsurface drainage [mm/step]
            & d_bas_out => soil_result%fluxes%groundwater_drainage, &         ! groundwater drainage [mm/step]
            & cap_out => soil_result%fluxes%capillary_rise, &                 ! capillary rise [mm/step]
            & d_flood_out => soil_result%fluxes%floodplain_infiltration, &    ! floodplain infiltration [mm/step]
            & v_bas => stores%groundwater_storage, &    ! groundwater storage [m3]
            & v_int => stores%subsurface_storage, &     ! subsurface storage [m3]
            & v_sup => stores%surface_storage)          ! surface storage [m3]

            ! Initialize quantities accumulated across HRUs.
            w_total = 0.0
            d_flood = 0.0

            ! Initializes other variables to accumulate (are used to write output files)
            et_mean = 0.0
            w_mean = 0.0
            et_canopy_mean = 0.0
            et_soil_mean = 0.0
            et_water_mean = 0.0
            si_mean = 0.0
            cap_mean = 0.0

            et_hru_mean = 0.0

            ! Catchments loop
            p_through = p_rain

            do i_catch = 1, n_catch

                !Reset Surface, subsurface and groundwater runoff at each unit-catchment loop
                q_sup_acc = 0.0
                q_int_acc = 0.0
                q_bas_acc = 0.0

                if (substitution_enabled(i_catch) == 1) cycle

                i_sub = sub_of_catch(i_catch)

                ! Manual controls for specialized calibration
                if ((i_sub < sub_first) .or. (i_sub > sub_last)) cycle

                area_catch = a_catch(i_catch)

                w_mean_acc = 0.0
                wm_mean_acc = 0.0
                q_cap_acc = 0.0

                q_evap(i_catch) = 0.0
                !Direct evaporation from open waters

                ! HRU loop
                do i_hru = 1, n_hru

                    if (hru_pct_all(i_catch, i_hru) .lt. 0.0001) then
                        cycle
                    end if

                    hru_pct = hru_pct_all(i_catch, i_hru)
                    a_flood = flooded_area(i_catch)

                    !Temporary variables
                    p = p_rain(i_catch)
                    w = w_soil(i_catch, i_hru)
                    si = si_all(i_catch, i_hru)
                    wm = wm_soil(i_sub, i_hru)
                    lat = lat_all(i_catch)
                    pa = p_air(i_catch)
                    ta = t_air(i_catch)
                    wind = u_air(i_catch)
                    rh = rh_air(i_catch)
                    solar = solar_all(i_catch)
                    lambda = lambda_soil(i_sub, i_hru)
                    t_prev = t_air_prev(i_catch)
                    lai = lai_all(i_hru, month, climate_id(i_catch))
                    alb = alb_all(i_hru, month, climate_id(i_catch))
                    z_veg = z_veg_all(i_hru, month, climate_id(i_catch))
                    rs = rs_all(i_hru, month, climate_id(i_catch))
                    b = b_soil(i_sub, i_hru)
                    k_int = k_int_all(i_sub, i_hru)
                    k_bas = k_bas_all(i_sub, i_hru)
                    cap = cap_max(i_sub, i_hru)
                    wc = cap_frac(i_sub, i_hru)
                    k_inf = k_flood(i_sub, i_hru)
                    d_infil = 0.0

                    if (ta .lt. -50.0 .or. ta .gt. 50.0) stop 'ERROR AIR TEMP SUB CELULA'
                    if (wind .lt. 0.0 .or. wind .gt. 100.) stop 'ERROR WIND SUB CELULA'
                    if (rh .lt. 0.0 .or. rh .gt. 100.01) stop 'ERROR UMIDITY SUB CELULA'

                    radiation_input = radiation_inputs(solar, ta, t_prev, rh, alb, lat, doy, use_rad_series, rad_option)
                    radiation_flux = compute_net_radiation(radiation_input)
                    lambda_e = lambda_rad
                    r_top = r_top_out
                    r_short = r_short_out
                    et_input = evapotranspiration_inputs(w, wm, pa, ta, wind, z_veg, rs)
                    et_context = prepare_evapotranspiration(et_model, et_input, radiation_flux, settings%model_timestep, &
                        & et_memory, settings%unrestricted_et_soil_water_fraction)
                    f_rs_saved = f_rs_next
                    canopy_solution = solve_interception(si, p, lai, et_canopy_pot, settings%model_timestep, &
                        & settings%canopy_storage_per_lai)
                    p = p_canopy
                    si = si_next
                    et_int = et_canopy
                    et_int_pot = et_canopy_pot
                    et_water_pot = et_water_pot_in
                    et_soil = compute_soil_et(et_model, et_context, f_energy)
                    et_total = et_soil + et_int

                    if (wm .gt. 0.001) then
                        soil_parameters_hru = soil_hru_parameters(wm, b, k_int, k_bas, lambda, cap, wc, k_inf)
                        soil_input = soil_inputs(p, et_soil, a_flood, area_catch, &
                            & settings%model_timestep, routing_method(i_catch) /= 0)
                        soil_result = solve_soil(soil_model, w, soil_parameters_hru, soil_input, &
                            & settings%subsurface_drainage_timescale)
                        if (use_dry_fix) write (*, *) 'Soil went dry'
                        w = w_next
                        et_soil = et_actual
                        d_sup = d_sup_out
                        d_int = d_int_out
                        d_bas = d_bas_out
                        cap = cap_out
                        d_infil = d_flood_out
                        et_total = et_soil + et_int
                    else
                        if (routing_method(i_catch) == 0) then
                            ! if open water (max_soil_water_storage=0.0), surface flow equals
                            ! interception
                            d_sup = p
                            d_int = 0.0
                            d_bas = 0.0
                            cap = 0.0
                            q_evap(i_catch) = (et_water_pot*1000.*area_catch*(hru_pct/100.))/settings%model_timestep
                            !Direct evaporation from open waters in m3/s
                        else
                            ! Considers evaporation in floodplain water
                            d_sup = p
                            d_int = 0.0
                            d_bas = 0.0
                            cap = 0.0
                            q_evap(i_catch) = et_water_pot
                        end if
                        et_total = et_int_pot
                    end if

                    et_hru(i_catch, i_hru) = et_total

                    w_soil(i_catch, i_hru) = w
                    si_all(i_catch, i_hru) = si
                    cap_flux(i_catch, i_hru) = cap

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
                    et_mean(i_catch) = et_mean(i_catch) + (et_soil + et_int)*(hru_pct/100.)
                    et_canopy_mean(i_catch) = et_canopy_mean(i_catch) + et_int*(hru_pct/100.)
                    et_soil_mean(i_catch) = et_soil_mean(i_catch) + et_soil*(hru_pct/100.)

                    if (routing_method(i_catch) == 1) then
                        !Summing infiltration for continuity equation
                        d_flood(i_catch) = d_flood(i_catch) + d_infil*hru_pct/100.*area_catch/a_flood
                    end if

                    ! Capillary flux converts from mm per model timestep to m3/s.
                    q_cap_acc = q_cap_acc + (hru_pct/100.)*(cap*1000.*area_catch)/(settings%model_timestep)

                    ! Updates linear reservoir volumes(m3)
                    v_bas(i_catch) = v_bas(i_catch) + q_bas*settings%model_timestep
                    v_int(i_catch) = v_int(i_catch) + q_int*settings%model_timestep
                    v_sup(i_catch) = v_sup(i_catch) + q_sup*settings%model_timestep

                    ! Updates Terrestrial Water Storage (mm)
                    w_total(i_catch) = w_total(i_catch) + (si + w)*(hru_pct/100.0)

                    ! Storages
                    w_mean(i_catch) = w_mean(i_catch) + w*(hru_pct/100.0)
                    si_mean(i_catch) = si_mean(i_catch) + si*(hru_pct/100.0)

                end do
                ! end HRU loop

                ! Takes water from groundwater reservoir by Capillary flux
                ! Check Negative volumes after retrieving water from groundwater reservoir
                if (v_bas(i_catch) - q_cap_acc*settings%model_timestep < 0.0) then
                    write (*, *) 'Capillarity very high! Vbas went dry. Please check CAP and WC.'
                end if
                v_bas(i_catch) = max(v_bas(i_catch) - q_cap_acc*settings%model_timestep, 0.0)
                ! Update volumes. Fernando & Paulo fixed in 25/01/2013 - limit negative volume in
                ! linear reservoir. FMF

                ! Calculate soil moisture as saturation degree
                ! (soil_water_storage/max_soil_water_storage weighted by HRU) !ASF 2020
                sat_mean(i_catch) = w_mean_acc/wm_mean_acc

                call update_catchment_routing( &
                    & settings, &
                    & catchment_coefficients, &
                    & stores, &
                    & exchange, &
                    & routing_method(i_catch), &
                    & i_catch, &
                    & i_sub)

                ! Calculates evapotranspiration indicators
                ! Evaporation from open water
                et_water_pot_all(i_catch) = et_water_pot
                ! mm per model timestep.
                ! Potential ET using all energy at the top of the atmosphere.
                et_top_pot(i_catch) = 1000.*r_top/(rho_w*lambda_e)
                ! Potential ET using shortwave radiation at the terrestrial surface.
                et_short_pot(i_catch) = 1000.*r_short/(rho_w*lambda_e)
                ! Throughfall accounts for canopy interception before soil input.
                ! for floodplain vertical balance in flood continuity eq.
                p_through(i_catch) = p

                !Updating Terrestrial Water Storage with Linear reservoirs (mm)
                linear_storage_total = v_bas(i_catch) + v_int(i_catch) + v_sup(i_catch)
                w_total(i_catch) = w_total(i_catch) + linear_storage_total/(area_catch*1000.0)

                w_bas_mean(i_catch) = v_bas(i_catch)/(area_catch*1000.0)
                w_int_mean(i_catch) = v_int(i_catch)/(area_catch*1000.0)
                w_sup_mean(i_catch) = v_sup(i_catch)/(area_catch*1000.0)

                !Changed to runoff aggregated
                d_bas_mean(i_catch) = (q_bas_acc/(area_catch*1000.0))*settings%model_timestep
                d_int_mean(i_catch) = (q_int_acc/(area_catch*1000.0))*settings%model_timestep
                d_sup_mean(i_catch) = (q_sup_acc/(area_catch*1000.0))*settings%model_timestep

            end do
            !End catchment loop

79 format(i5, 12f6.1)
        end associate
    end subroutine advance_land

end module land_step
