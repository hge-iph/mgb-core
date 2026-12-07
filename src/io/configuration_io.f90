module configuration_io
    use config, only: &
        & boundaries_enabled, &
        & assimilation_enabled, &
        & assimilation_timescale_fraction, &
        & configured_assimilation_min_consecutive => assimilation_min_consecutive_observations, &
        & lateral_connections_enabled, &
        & wind_stress_enabled

    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: read_model_configuration

contains

    subroutine read_model_configuration
        use date_time, only: &
            & calculate_julian_day, &
            & calculate_timestep_count, &
            & convert_julian_day_to_calendar, &
            & parse_date_string
        use config, only: &
            & penman_monteith_method, &
            & simulation_origin_time, &
            & single_layer_method, &
            & et_method, &
            & soil_method
        use state, only: &
            & day, &
            & hour, &
            & julian_day, &
            & minute, &
            & month, &
            & year
        use config, only: &
            & subsurface_drainage_timescale, &
            & initial_soil_water_fraction, &
            & unrestricted_et_soil_water_fraction, &
            & canopy_storage_per_lai, &
            & reference_discharge_coefficient, &
            & reference_discharge_exponent, &
            & configured_muskingum_substep_count => muskingum_substep_count, &
            & catchment_count, &
            & climate_region_count, &
            & io_unit_config, &
            & downstream_water_surface_slope, &
            & first_subbasin, &
            & hru_count, &
            & input_directory, &
            & last_subbasin, &
            & model_timestep, &
            & monthly_radiation_option, &
            & routing_mode, &
            & subbasin_count, &
            & thread_count, &
            & timestep_count, &
            & courant_alpha, &
            & use_humidity_timeseries, &
            & use_pressure_timeseries, &
            & use_radiation_timeseries, &
            & use_temperature_timeseries, &
            & use_wind_timeseries, &
            & hotstart_read_mode, &
            & hotstart_write_mode, &
            & write_discharge, &
            & write_evapotranspiration, &
            & write_flooded_area, &
            & write_groundwater_flux, &
            & write_groundwater_storage, &
            & write_flooded_level, &
            & write_interception_evaporation, &
            & write_interception_storage, &
            & write_open_water_evaporation, &
            & write_potential_open_water_evaporation, &
            & write_runoff, &
            & write_soil_water, &
            & write_soil_saturation, &
            & write_soil_vegetation_evapotranspiration, &
            & write_subsurface_flux, &
            & write_subsurface_storage, &
            & write_surface_flux, &
            & write_surface_storage, &
            & write_surface_water, &
            & write_total_water_storage, &
            & write_water_hru_evaporation, &
            & write_water_surface_elevation

        implicit none

        ! Meteorological forcing timestep in seconds.
        character(len=40) :: simulation_start
        character(len=40) :: simulation_end

        character(4096) :: config_line
        integer :: config_status
        integer :: config_index
        integer :: config_code
        integer(int32) :: i_yr_end
        integer(int32) :: i_mo_end
        integer(int32) :: i_day_end
        integer(int32) :: i_hr_end
        integer(int32) :: i_min_end
        real(real64) jday_end

        ! Parse as real to detect fractional values even on compilers that coerce
        ! a real namelist token into an integer. Routing stores the validated integer.
        real(real64) :: muskingum_substep_count
        real(real64) :: assimilation_min_consecutive_observations
        real(real32) :: downstream_boundary_slope
        namelist /model/ &
            & et_method, &
            & soil_method, &
            & simulation_start, &
            & simulation_end, &
            & model_timestep, &
            & hotstart_read_mode, &
            & hotstart_write_mode, &
            & first_subbasin, &
            & last_subbasin, &
            & catchment_count, &
            & hru_count, &
            & subbasin_count, &
            & climate_region_count, &
            & initial_soil_water_fraction, &
            & unrestricted_et_soil_water_fraction, &
            & canopy_storage_per_lai, &
            & subsurface_drainage_timescale
        namelist /forcing/ &
            & use_temperature_timeseries, &
            & use_radiation_timeseries, &
            & use_humidity_timeseries, &
            & use_wind_timeseries, &
            & use_pressure_timeseries, &
            & monthly_radiation_option
        namelist /routing/ &
            & routing_mode, &
            & thread_count, &
            & downstream_boundary_slope, &
            & courant_alpha, &
            & reference_discharge_coefficient, &
            & reference_discharge_exponent, &
            & muskingum_substep_count, &
            & boundaries_enabled, &
            & assimilation_enabled, &
            & assimilation_timescale_fraction, &
            & assimilation_min_consecutive_observations, &
            & lateral_connections_enabled, &
            & wind_stress_enabled
        namelist /output/ &
            & write_discharge, &
            & write_water_surface_elevation, &
            & write_flooded_level, &
            & write_runoff, &
            & write_soil_water, &
            & write_soil_saturation, &
            & write_total_water_storage, &
            & write_surface_water, &
            & write_evapotranspiration, &
            & write_interception_evaporation, &
            & write_soil_vegetation_evapotranspiration, &
            & write_open_water_evaporation, &
            & write_water_hru_evaporation, &
            & write_potential_open_water_evaporation, &
            & write_groundwater_storage, &
            & write_subsurface_storage, &
            & write_surface_storage, &
            & write_interception_storage, &
            & write_groundwater_flux, &
            & write_subsurface_flux, &
            & write_surface_flux, &
            & write_flooded_area

        muskingum_substep_count = real(configured_muskingum_substep_count, real64)
        assimilation_min_consecutive_observations = real(configured_assimilation_min_consecutive, real64)

        open (io_unit_config, file=input_directory//'config.nml', status='old', action='read')
        do
            read (io_unit_config, '(a)', iostat=config_status) config_line
            if (config_status /= 0) exit
            config_index = index(config_line, '!')
            if (config_index > 0) config_line = config_line(:config_index - 1)
            do config_index = 1, len_trim(config_line)
                config_code = iachar(config_line(config_index:config_index))
                if (config_code >= iachar('A') .and. config_code <= iachar('Z')) &
                    & config_line(config_index:config_index) = achar(config_code + 32)
            end do
            if (index(config_line, 'reservoir_method') > 0 .or. index(config_line, 'reservoir_count') > 0 .or. &
                & index(config_line, 'reservoir_substitution_enabled') > 0) &
                & error stop 'Retired reservoir keys: remove them and use assimilation_enabled with assimilation.txt'
        end do
        rewind (io_unit_config)
        read (io_unit_config, nml=model)
        if (et_method /= penman_monteith_method) error stop 'Unknown et_method'
        if (soil_method /= single_layer_method) error stop 'Unknown soil_method'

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
        julian_day = calculate_julian_day(year, month, day, hour, minute)
        simulation_origin_time = anint(julian_day*1440.0_real64)*60
        jday_end = calculate_julian_day(i_yr_end, i_mo_end, i_day_end, i_hr_end, i_min_end)
        timestep_count = calculate_timestep_count(jday_end, julian_day, real(model_timestep, real64)) + 1

        read (io_unit_config, nml=forcing)

        read (io_unit_config, nml=routing)

        if (.not. ieee_is_finite(assimilation_timescale_fraction) .or. assimilation_timescale_fraction <= 0) &
            & error stop 'assimilation_timescale_fraction must be finite and positive'
        if (.not. ieee_is_finite(assimilation_timescale_fraction*real(model_timestep, real64))) &
            & error stop 'assimilation_timescale_fraction produces a nonfinite response time'
        if (.not. ieee_is_finite(assimilation_min_consecutive_observations)) &
            & error stop 'assimilation_min_consecutive_observations must be a positive integer'
        if (assimilation_min_consecutive_observations < 1 .or. &
            & assimilation_min_consecutive_observations > real(huge(configured_assimilation_min_consecutive), real64)) &
            & error stop 'assimilation_min_consecutive_observations must be a positive integer'
        configured_assimilation_min_consecutive = int(assimilation_min_consecutive_observations, int32)
        if (real(configured_assimilation_min_consecutive, real64) /= assimilation_min_consecutive_observations) &
            & error stop 'assimilation_min_consecutive_observations must be an integer'

        if (.not. ieee_is_finite(reference_discharge_coefficient) .or. reference_discharge_coefficient <= 0.0) &
            & error stop 'reference_discharge_coefficient must be finite and positive'
        if (.not. ieee_is_finite(reference_discharge_exponent) .or. reference_discharge_exponent <= 0.0) &
            & error stop 'reference_discharge_exponent must be finite and positive'
        if (.not. ieee_is_finite(muskingum_substep_count)) &
            & error stop 'muskingum_substep_count must be a finite positive integer'
        if (muskingum_substep_count < 1.0_real64 .or. &
            & muskingum_substep_count > real(huge(configured_muskingum_substep_count) - 1, real64)) &
            & error stop 'muskingum_substep_count must be a positive integer with room for the endpoint'
        configured_muskingum_substep_count = int(muskingum_substep_count, int32)
        if (real(configured_muskingum_substep_count, real64) /= muskingum_substep_count) &
            & error stop 'muskingum_substep_count must be an integer'

        if (boundaries_enabled < 0 .or. boundaries_enabled > 1 .or. &
            & assimilation_enabled < 0 .or. assimilation_enabled > 1 .or. &
            & wind_stress_enabled < 0 .or. wind_stress_enabled > 1) error stop 'River extension flags must be zero or one'
        if (lateral_connections_enabled < 0 .or. lateral_connections_enabled > 1) error stop 'Invalid lateral connection flag'
        if (lateral_connections_enabled == 1 .and. routing_mode /= 1) error stop 'Connections require inertial routing'
        if (wind_stress_enabled > 0 .and. routing_mode /= 1) error stop 'Wind stress requires inertial routing'
        downstream_water_surface_slope = downstream_boundary_slope
        downstream_water_surface_slope = downstream_water_surface_slope*0.001

        read (io_unit_config, nml=output)

        close (io_unit_config)

        return
    end

end module configuration_io
