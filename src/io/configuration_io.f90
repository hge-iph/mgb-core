module configuration_io

    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: read_model_configuration

contains

    subroutine read_model_configuration( &
        & settings, &
        & clock, &
        & io, &
        & basin, &
        & weather_options, &
        & routing_settings, &
        & reservoir_inputs)
        use date_time, only: &
            & calculate_julian_day, &
            & calculate_timestep_count

        use configuration_types, only: &
            & run_settings, &
            & simulation_clock, &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry
        use meteorology_types, only: &
            & meteorological_options
        use river_types, only: &
            & routing_options
        use reservoir_types, only: &
            & reservoir_data
        use file_units, only: &
            & io_unit_config

        implicit none

        type(run_settings), intent(inout) :: settings
        type(simulation_clock), intent(inout) :: clock
        type(io_settings), intent(inout) :: io
        type(catchment_geometry), intent(inout) :: basin
        type(meteorological_options), intent(inout) :: weather_options
        type(routing_options), intent(inout) :: routing_settings
        type(reservoir_data), intent(inout) :: reservoir_inputs

        real(real32) :: initial_soil_water_fraction
        real(real32) :: unrestricted_et_soil_water_fraction
        real(real32) :: canopy_storage_per_lai
        real(real32) :: subsurface_drainage_timescale
        real(real32) :: reference_discharge_coefficient
        real(real32) :: reference_discharge_exponent
        ! A real adapter rejects fractional tokens even when a compiler coerces integers.
        real(real64) :: muskingum_substep_count
        integer(int32) :: reservoir_method
        integer(int32) :: et_method
        integer(int32) :: soil_method
        real(real32) :: model_timestep
        integer(int32) :: hotstart_read_mode
        integer(int32) :: hotstart_write_mode
        integer(int32) :: first_subbasin
        integer(int32) :: last_subbasin
        integer(int32) :: catchment_count
        integer(int32) :: hru_count
        integer(int32) :: subbasin_count
        integer(int32) :: climate_region_count
        integer(int32) :: reservoir_substitution_enabled
        integer(int32) :: reservoir_count
        integer(int32) :: use_temperature_timeseries
        integer(int32) :: use_radiation_timeseries
        integer(int32) :: use_humidity_timeseries
        integer(int32) :: use_wind_timeseries
        integer(int32) :: use_pressure_timeseries
        integer(int32) :: monthly_radiation_option
        integer(int32) :: routing_mode
        integer(int32) :: boundaries_enabled
        integer(int32) :: wind_stress_enabled
        integer(int32) :: lateral_connections_enabled
        integer(int32) :: thread_count
        real(real64) :: courant_alpha
        integer(int32) :: write_discharge
        integer(int32) :: write_water_surface_elevation
        integer(int32) :: write_flooded_level
        integer(int32) :: write_runoff
        integer(int32) :: write_soil_water
        integer(int32) :: write_soil_saturation
        integer(int32) :: write_total_water_storage
        integer(int32) :: write_surface_water
        integer(int32) :: write_evapotranspiration
        integer(int32) :: write_interception_evaporation
        integer(int32) :: write_soil_vegetation_evapotranspiration
        integer(int32) :: write_open_water_evaporation
        integer(int32) :: write_water_hru_evaporation
        integer(int32) :: write_potential_open_water_evaporation
        integer(int32) :: write_groundwater_storage
        integer(int32) :: write_subsurface_storage
        integer(int32) :: write_surface_storage
        integer(int32) :: write_interception_storage
        integer(int32) :: write_groundwater_flux
        integer(int32) :: write_subsurface_flux
        integer(int32) :: write_surface_flux
        integer(int32) :: write_flooded_area

        ! Meteorological forcing timestep in seconds.
        character(len=40) :: simulation_start
        character(len=40) :: simulation_end

        integer(int32) :: i_yr_end
        integer(int32) :: i_mo_end
        integer(int32) :: i_day_end
        integer(int32) :: i_hr_end
        integer(int32) :: i_min_end
        real(real64) :: jday_end

        real(real32) :: downstream_boundary_slope
        ! Downstream boundary slope in metres per kilometre.

        ! Namelist adapters retain bare keys while domain objects own the values.

        namelist /model/ reservoir_method, et_method, soil_method, simulation_start, simulation_end, model_timestep, &
            & hotstart_read_mode, &
            & hotstart_write_mode, first_subbasin, last_subbasin, catchment_count, hru_count, &
            & subbasin_count, climate_region_count, reservoir_substitution_enabled, reservoir_count, &
            & initial_soil_water_fraction, unrestricted_et_soil_water_fraction, canopy_storage_per_lai, &
            & subsurface_drainage_timescale

        namelist /forcing/ use_temperature_timeseries, use_radiation_timeseries, &
            & use_humidity_timeseries, use_wind_timeseries, use_pressure_timeseries, &
            & monthly_radiation_option

        namelist /routing/ routing_mode, thread_count, downstream_boundary_slope, courant_alpha, &
            & reference_discharge_coefficient, reference_discharge_exponent, muskingum_substep_count, &
            & boundaries_enabled, wind_stress_enabled, lateral_connections_enabled

        namelist /output/ write_discharge, write_water_surface_elevation, write_flooded_level, &
            & write_runoff, write_soil_water, write_soil_saturation, write_total_water_storage, &
            & write_surface_water, write_evapotranspiration, write_interception_evaporation, &
            & write_soil_vegetation_evapotranspiration, write_open_water_evaporation, &
            & write_water_hru_evaporation, write_potential_open_water_evaporation, &
            & write_groundwater_storage, write_subsurface_storage, write_surface_storage, &
            & write_interception_storage, write_groundwater_flux, write_subsurface_flux, &
            & write_surface_flux, write_flooded_area

        ! Local adapters preserve the published namelist keys and configured defaults.
        associate ( &
            & method => reservoir_inputs%method, &
            & use_res => reservoir_inputs%reservoir_substitution_enabled, &
            & n_res => reservoir_inputs%reservoir_count, &    ! reservoir count [1]
            & et_model => settings%et_method, &
            & soil_model => settings%soil_method, &
            & dt_model => settings%model_timestep, &    ! model timestep [s]
            & sub_first => settings%first_subbasin, &
            & sub_last => settings%last_subbasin, &
            & n_steps => settings%timestep_count, &     ! timestep count [1]
            & hot_read => io%hotstart_read_mode, &
            & hot_write => io%hotstart_write_mode, &
            & save_q => io%write_discharge, &
            & save_stage => io%write_water_surface_elevation, &
            & save_hand => io%write_flooded_level, &
            & save_runoff => io%write_runoff, &
            & save_w_soil => io%write_soil_water, &
            & save_sat => io%write_soil_saturation, &
            & save_w_total => io%write_total_water_storage, &
            & save_w_river => io%write_surface_water, &
            & save_et => io%write_evapotranspiration, &
            & save_et_canopy => io%write_interception_evaporation, &
            & save_et_soil => io%write_soil_vegetation_evapotranspiration, &
            & save_et_water => io%write_open_water_evaporation, &
            & save_et_hru => io%write_water_hru_evaporation, &
            & save_et_pot => io%write_potential_open_water_evaporation, &
            & save_v_bas => io%write_groundwater_storage, &
            & save_v_int => io%write_subsurface_storage, &
            & save_v_sup => io%write_surface_storage, &
            & save_si => io%write_interception_storage, &
            & save_d_bas => io%write_groundwater_flux, &
            & save_d_int => io%write_subsurface_flux, &
            & save_d_sup => io%write_surface_flux, &
            & save_flood => io%write_flooded_area, &
            & in_dir => io%input_directory, &
            & n_catch => basin%catchment_count, &           ! catchment count [1]
            & n_hru => basin%hru_count, &                   ! hru count [1]
            & n_sub => basin%subbasin_count, &              ! subbasin count [1]
            & n_climate => basin%climate_region_count, &    ! climate region count [1]
            & use_t_series => weather_options%use_temperature_timeseries, &
            & use_rad_series => weather_options%use_radiation_timeseries, &
            & use_rh_series => weather_options%use_humidity_timeseries, &
            & use_u_series => weather_options%use_wind_timeseries, &
            & use_p_series => weather_options%use_pressure_timeseries, &
            & rad_option => weather_options%monthly_radiation_option, &
            & route_mode => routing_settings%routing_mode, &
            & n_threads => routing_settings%thread_count, &                     ! thread count [1]
            & alpha_cfl => routing_settings%courant_alpha, &                    ! courant alpha [1]
            & use_2d => routing_settings%pseudo_2d_enabled, &
            & b_overland => routing_settings%overland_flow_width, &             ! overland flow width [m]
            & n_overland => routing_settings%overland_manning_n, &              ! overland manning n [s/m^(1/3)]
            & s_outlet => routing_settings%downstream_water_surface_slope, &    ! downstream water surface slope [1]
            & year => clock%year, &
            & month => clock%month, &
            & day => clock%day, &
            & hour => clock%hour, &
            & minute => clock%minute, &
            & jday => clock%julian_day)

            reservoir_method = method
            et_method = et_model
            soil_method = soil_model
            model_timestep = dt_model
            hotstart_read_mode = hot_read
            hotstart_write_mode = hot_write
            first_subbasin = sub_first
            last_subbasin = sub_last
            catchment_count = n_catch
            hru_count = n_hru
            subbasin_count = n_sub
            climate_region_count = n_climate
            reservoir_substitution_enabled = use_res
            reservoir_count = n_res
            use_temperature_timeseries = use_t_series
            use_radiation_timeseries = use_rad_series
            use_humidity_timeseries = use_rh_series
            use_wind_timeseries = use_u_series
            use_pressure_timeseries = use_p_series
            monthly_radiation_option = rad_option
            routing_mode = route_mode
            boundaries_enabled = routing_settings%boundaries_enabled
            wind_stress_enabled = routing_settings%wind_stress_enabled
            lateral_connections_enabled = routing_settings%lateral_connections_enabled
            thread_count = n_threads
            courant_alpha = alpha_cfl
            write_discharge = save_q
            write_water_surface_elevation = save_stage
            write_flooded_level = save_hand
            write_runoff = save_runoff
            write_soil_water = save_w_soil
            write_soil_saturation = save_sat
            write_total_water_storage = save_w_total
            write_surface_water = save_w_river
            write_evapotranspiration = save_et
            write_interception_evaporation = save_et_canopy
            write_soil_vegetation_evapotranspiration = save_et_soil
            write_open_water_evaporation = save_et_water
            write_water_hru_evaporation = save_et_hru
            write_potential_open_water_evaporation = save_et_pot
            write_groundwater_storage = save_v_bas
            write_subsurface_storage = save_v_int
            write_surface_storage = save_v_sup
            write_interception_storage = save_si
            write_groundwater_flux = save_d_bas
            write_subsurface_flux = save_d_int
            write_surface_flux = save_d_sup
            write_flooded_area = save_flood

            initial_soil_water_fraction = settings%initial_soil_water_fraction
            unrestricted_et_soil_water_fraction = settings%unrestricted_et_soil_water_fraction
            canopy_storage_per_lai = settings%canopy_storage_per_lai
            subsurface_drainage_timescale = settings%subsurface_drainage_timescale
            reference_discharge_coefficient = routing_settings%reference_discharge_coefficient
            reference_discharge_exponent = routing_settings%reference_discharge_exponent
            muskingum_substep_count = real(routing_settings%muskingum_substep_count, real64)

            open (io_unit_config, file=in_dir//'config.nml', status='old', action='read')
            read (io_unit_config, nml=model)
            if (.not. ieee_is_finite(initial_soil_water_fraction) .or. &
                & initial_soil_water_fraction < 0.0 .or. initial_soil_water_fraction > 1.0) &
                & error stop 'initial_soil_water_fraction must be finite and in [0,1]'
            ! The unrestricted threshold must exceed the fixed 0.1 WM wilting threshold.
            if (.not. ieee_is_finite(unrestricted_et_soil_water_fraction) .or. &
                & unrestricted_et_soil_water_fraction <= 0.1 .or. unrestricted_et_soil_water_fraction > 1.0) &
                & error stop 'unrestricted_et_soil_water_fraction must be finite and in (0.1,1]'
            if (.not. ieee_is_finite(canopy_storage_per_lai) .or. canopy_storage_per_lai < 0.0) &
                & error stop 'canopy_storage_per_lai must be finite and nonnegative'

            if (.not. ieee_is_finite(subsurface_drainage_timescale) .or. subsurface_drainage_timescale <= 0.0) &
                & error stop 'subsurface_drainage_timescale must be finite and positive [days]'

            settings%initial_soil_water_fraction = initial_soil_water_fraction
            settings%unrestricted_et_soil_water_fraction = unrestricted_et_soil_water_fraction
            settings%canopy_storage_per_lai = canopy_storage_per_lai
            settings%subsurface_drainage_timescale = subsurface_drainage_timescale
            method = reservoir_method
            et_model = et_method
            soil_model = soil_method
            dt_model = model_timestep
            hot_read = hotstart_read_mode
            hot_write = hotstart_write_mode
            sub_first = first_subbasin
            sub_last = last_subbasin
            n_catch = catchment_count
            n_hru = hru_count
            n_sub = subbasin_count
            n_climate = climate_region_count
            use_res = reservoir_substitution_enabled
            n_res = reservoir_count

            ! Parse start and end simulation dates from strings
            call parse_date_string( &
                & simulation_start, &
                & year, &
                & month, &
                & day, &
                & hour, &
                & minute)
            call parse_date_string( &
                & simulation_end, &
                & i_yr_end, &
                & i_mo_end, &
                & i_day_end, &
                & i_hr_end, &
                & i_min_end)

            ! Compute number of time steps using start/end julian day and hour
            jday = calculate_julian_day(year, month, day, hour, minute)
            jday_end = calculate_julian_day(i_yr_end, i_mo_end, i_day_end, i_hr_end, i_min_end)
            n_steps = calculate_timestep_count(jday_end, jday, real(model_timestep, real64)) + 1

            read (io_unit_config, nml=forcing)
            use_t_series = use_temperature_timeseries
            use_rad_series = use_radiation_timeseries
            use_rh_series = use_humidity_timeseries
            use_u_series = use_wind_timeseries
            use_p_series = use_pressure_timeseries
            rad_option = monthly_radiation_option

            ! Pseudo-2D routing remains disabled by the current runtime interface.
            use_2d = 0
            b_overland = 10.0
            n_overland = 0.1

            read (io_unit_config, nml=routing)
            if (.not. ieee_is_finite(reference_discharge_coefficient) .or. reference_discharge_coefficient <= 0.0) &
                & error stop 'reference_discharge_coefficient must be finite and positive'
            if (.not. ieee_is_finite(reference_discharge_exponent) .or. reference_discharge_exponent <= 0.0) &
                & error stop 'reference_discharge_exponent must be finite and positive'
            if (.not. ieee_is_finite(muskingum_substep_count)) &
                & error stop 'muskingum_substep_count must be a finite positive integer'
            if (muskingum_substep_count < 1.0_real64 .or. &
                & muskingum_substep_count > real(huge(routing_settings%muskingum_substep_count) - 1, real64)) &
                & error stop 'muskingum_substep_count must be a positive integer with room for the endpoint'
            routing_settings%muskingum_substep_count = int(muskingum_substep_count, int32)
            if (real(routing_settings%muskingum_substep_count, real64) /= muskingum_substep_count) &
                & error stop 'muskingum_substep_count must be an integer'

            routing_settings%reference_discharge_coefficient = reference_discharge_coefficient
            routing_settings%reference_discharge_exponent = reference_discharge_exponent
            route_mode = routing_mode
            routing_settings%boundaries_enabled = boundaries_enabled
            routing_settings%wind_stress_enabled = wind_stress_enabled
            routing_settings%lateral_connections_enabled = lateral_connections_enabled
            if (boundaries_enabled < 0 .or. boundaries_enabled > 1 .or. &
                & wind_stress_enabled < 0 .or. wind_stress_enabled > 1 .or. &
                & lateral_connections_enabled < 0 .or. lateral_connections_enabled > 1) &
                & error stop 'River extension flags must be zero or one'
            if (max(boundaries_enabled, wind_stress_enabled, lateral_connections_enabled) > 0 .and. route_mode /= 1) &
                & error stop 'River extensions require local-inertial routing_mode=1'
            n_threads = thread_count
            alpha_cfl = courant_alpha

            s_outlet = downstream_boundary_slope
            s_outlet = s_outlet*0.001

            read (io_unit_config, nml=output)
            save_q = write_discharge
            save_stage = write_water_surface_elevation
            save_hand = write_flooded_level
            save_runoff = write_runoff
            save_w_soil = write_soil_water
            save_sat = write_soil_saturation
            save_w_total = write_total_water_storage
            save_w_river = write_surface_water
            save_et = write_evapotranspiration
            save_et_canopy = write_interception_evaporation
            save_et_soil = write_soil_vegetation_evapotranspiration
            save_et_water = write_open_water_evaporation
            save_et_hru = write_water_hru_evaporation
            save_et_pot = write_potential_open_water_evaporation
            save_v_bas = write_groundwater_storage
            save_v_int = write_subsurface_storage
            save_v_sup = write_surface_storage
            save_si = write_interception_storage
            save_d_bas = write_groundwater_flux
            save_d_int = write_subsurface_flux
            save_d_sup = write_surface_flux
            save_flood = write_flooded_area

            close (io_unit_config)
        end associate
    end subroutine read_model_configuration

    subroutine parse_date_string( &
        & date_str, &
        & year, &
        & month, &
        & day, &
        & hour, &
        & minute)

        implicit none
        character(len=40), intent(in) :: date_str
        integer(int32), intent(out) :: year
        integer(int32), intent(out) :: month
        integer(int32), intent(out) :: day
        integer(int32), intent(out) :: hour
        integer(int32), intent(out) :: minute

        ! Read date in format "YYYY-MM-DD HH:mm"
        read (date_str, '(I4,1X,I2,1X,I2,1X,I2,1X,I2)') year, month, day, hour, minute

        if (hour > 23) error stop 'Hour cannot be larger than 23.'
        if (hour < 0) error stop 'Hour cannot be negative.'
        if (month < 1 .or. day < 1 .or. year < 1) error stop 'Calendar date cannot be negative.'
        if (month > 12 .or. day > 31) error stop 'Calendar date is not allowed.'

    end subroutine parse_date_string

end module configuration_io
