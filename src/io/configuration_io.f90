module configuration_io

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
        use state, only: &
            & day, &
            & hour, &
            & julian_day, &
            & minute, &
            & month, &
            & year
        use config, only: &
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
            & overland_flow_width, &
            & overland_manning_n, &
            & pseudo_2d_enabled, &
            & reservoir_count, &
            & reservoir_substitution_enabled, &
            & routing_mode, &
            & subbasin_count, &
            & thread_count, &
            & timestep_count, &
            & water_extraction_enabled, &
            & water_return_enable, &
            & reservoir_volume_extraction, &
            & inertial_flow_extraction, &
            & water_extraction_groundwater_only, &
            & water_extraction_surface_only, &
            & water_extraction_subsurface_only, &
            & water_use_withdrawal_file, &
            & water_use_consumption_file, &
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
            & write_water_surface_elevation, &
            & write_water_use

        implicit none

        ! Meteorological forcing timestep in seconds.
        character(len=40) :: simulation_start
        character(len=40) :: simulation_end

        integer(int32) :: i_yr_end
        integer(int32) :: i_mo_end
        integer(int32) :: i_day_end
        integer(int32) :: i_hr_end
        integer(int32) :: i_min_end
        real(real64) jday_end

        real(real32) :: downstream_boundary_slope
        ! Downstream boundary slope in metres per kilometre.

        ! Output controls are imported from config and used directly by the namelist.

        namelist /model/ simulation_start, simulation_end, model_timestep, hotstart_read_mode, &
            & hotstart_write_mode, first_subbasin, last_subbasin, catchment_count, hru_count, &
            & subbasin_count, climate_region_count, reservoir_substitution_enabled, reservoir_count, &
            & water_extraction_enabled, water_return_enable, reservoir_volume_extraction, &
            & inertial_flow_extraction, &
            & water_extraction_groundwater_only, &
            & water_extraction_surface_only, water_extraction_subsurface_only, &
            & water_use_withdrawal_file, water_use_consumption_file

        namelist /forcing/ use_temperature_timeseries, use_radiation_timeseries, &
            & use_humidity_timeseries, use_wind_timeseries, use_pressure_timeseries, &
            & monthly_radiation_option

        namelist /routing/ routing_mode, thread_count, downstream_boundary_slope, courant_alpha

        namelist /output/ write_discharge, write_water_surface_elevation, write_flooded_level, &
            & write_runoff, write_soil_water, write_soil_saturation, write_total_water_storage, &
            & write_surface_water, write_evapotranspiration, write_interception_evaporation, &
            & write_soil_vegetation_evapotranspiration, write_open_water_evaporation, &
            & write_water_hru_evaporation, write_potential_open_water_evaporation, &
            & write_groundwater_storage, write_subsurface_storage, write_surface_storage, &
            & write_interception_storage, write_groundwater_flux, write_subsurface_flux, &
            & write_surface_flux, write_flooded_area, write_water_use

        open (io_unit_config, file=input_directory//'config.nml', status='old', action='read')
        read (io_unit_config, nml=model)

        if (water_extraction_enabled /= 0 .and. water_extraction_enabled /= 1) then
            error stop 'water_extraction_enabled must be 0 or 1'
        end if
        if (water_return_enable /= 0 .and. water_return_enable /= 1) then
            error stop 'water_return_enable must be 0 or 1'
        end if
        if (reservoir_volume_extraction /= 0 .and. reservoir_volume_extraction /= 1) then
            error stop 'reservoir_volume_extraction must be 0 or 1'
        end if
        if (inertial_flow_extraction /= 0 .and. inertial_flow_extraction /= 1) then
            error stop 'inertial_flow_extraction must be 0 or 1'
        end if
        if (reservoir_volume_extraction == 1 .and. inertial_flow_extraction == 1) then
            error stop 'Enable only one water extraction method'
        end if
        if (inertial_flow_extraction == 1 .and. water_extraction_enabled == 0) then
            error stop 'inertial_flow_extraction requires water_extraction_enabled = 1'
        end if
        if (reservoir_volume_extraction == 0) then
            water_extraction_groundwater_only = 0
            water_extraction_surface_only = 0
            water_extraction_subsurface_only = 0
        else
            if (water_extraction_groundwater_only /= 0 .and. water_extraction_groundwater_only /= 1) then
                error stop 'water_extraction_groundwater_only must be 0 or 1'
            end if
            if (water_extraction_surface_only /= 0 .and. water_extraction_surface_only /= 1) then
                error stop 'water_extraction_surface_only must be 0 or 1'
            end if
            if (water_extraction_subsurface_only /= 0 .and. water_extraction_subsurface_only /= 1) then
                error stop 'water_extraction_subsurface_only must be 0 or 1'
            end if
            if (water_extraction_groundwater_only + water_extraction_surface_only &
                & + water_extraction_subsurface_only > 1) then
                error stop 'Only one water extraction storage option can be enabled'
            end if
        end if
        if (water_return_enable == 1 .and. water_extraction_enabled == 0) then
            error stop 'water_return_enable requires water_extraction_enabled = 1'
        end if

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
        jday_end = calculate_julian_day(i_yr_end, i_mo_end, i_day_end, i_hr_end, i_min_end)
        timestep_count = calculate_timestep_count(jday_end, julian_day, real(model_timestep, real64)) + 1

        read (io_unit_config, nml=forcing)

        ! Pseudo-2D routing remains disabled by the current runtime interface.
        pseudo_2d_enabled = 0
        overland_flow_width = 10.0
        overland_manning_n = 0.1

        read (io_unit_config, nml=routing)

        if (inertial_flow_extraction == 1 .and. routing_mode /= 1) then
            error stop 'inertial_flow_extraction requires routing_mode = 1'
        end if

        downstream_water_surface_slope = downstream_boundary_slope
        downstream_water_surface_slope = downstream_water_surface_slope*0.001

        read (io_unit_config, nml=output)

        if (write_water_use /= 0 .and. write_water_use /= 1) then
            error stop 'write_water_use must be 0 or 1'
        end if
        if (write_water_use == 1 .and. water_extraction_enabled == 0) then
            error stop 'write_water_use requires water_extraction_enabled = 1'
        end if

        close (io_unit_config)

        return
    end

end module configuration_io
