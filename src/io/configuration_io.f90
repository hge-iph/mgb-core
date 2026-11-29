module configuration_io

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
        real(real64) jday_end

        real(real32) :: downstream_boundary_slope
        ! Downstream boundary slope in metres per kilometre.

        ! Namelist adapters retain bare keys while domain objects own the values.

        namelist /model/ reservoir_method, et_method, soil_method, simulation_start, simulation_end, model_timestep, &
            & hotstart_read_mode, &
            & hotstart_write_mode, first_subbasin, last_subbasin, catchment_count, hru_count, &
            & subbasin_count, climate_region_count, reservoir_substitution_enabled, reservoir_count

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
            & write_surface_flux, write_flooded_area

        ! Local adapters preserve the published namelist keys and configured defaults.
        reservoir_method = reservoir_inputs%method
        et_method = settings%et_method
        soil_method = settings%soil_method
        model_timestep = settings%model_timestep
        hotstart_read_mode = io%hotstart_read_mode
        hotstart_write_mode = io%hotstart_write_mode
        first_subbasin = settings%first_subbasin
        last_subbasin = settings%last_subbasin
        catchment_count = basin%catchment_count
        hru_count = basin%hru_count
        subbasin_count = basin%subbasin_count
        climate_region_count = basin%climate_region_count
        reservoir_substitution_enabled = reservoir_inputs%reservoir_substitution_enabled
        reservoir_count = reservoir_inputs%reservoir_count
        use_temperature_timeseries = weather_options%use_temperature_timeseries
        use_radiation_timeseries = weather_options%use_radiation_timeseries
        use_humidity_timeseries = weather_options%use_humidity_timeseries
        use_wind_timeseries = weather_options%use_wind_timeseries
        use_pressure_timeseries = weather_options%use_pressure_timeseries
        monthly_radiation_option = weather_options%monthly_radiation_option
        routing_mode = routing_settings%routing_mode
        thread_count = routing_settings%thread_count
        courant_alpha = routing_settings%courant_alpha
        write_discharge = io%write_discharge
        write_water_surface_elevation = io%write_water_surface_elevation
        write_flooded_level = io%write_flooded_level
        write_runoff = io%write_runoff
        write_soil_water = io%write_soil_water
        write_soil_saturation = io%write_soil_saturation
        write_total_water_storage = io%write_total_water_storage
        write_surface_water = io%write_surface_water
        write_evapotranspiration = io%write_evapotranspiration
        write_interception_evaporation = io%write_interception_evaporation
        write_soil_vegetation_evapotranspiration = io%write_soil_vegetation_evapotranspiration
        write_open_water_evaporation = io%write_open_water_evaporation
        write_water_hru_evaporation = io%write_water_hru_evaporation
        write_potential_open_water_evaporation = io%write_potential_open_water_evaporation
        write_groundwater_storage = io%write_groundwater_storage
        write_subsurface_storage = io%write_subsurface_storage
        write_surface_storage = io%write_surface_storage
        write_interception_storage = io%write_interception_storage
        write_groundwater_flux = io%write_groundwater_flux
        write_subsurface_flux = io%write_subsurface_flux
        write_surface_flux = io%write_surface_flux
        write_flooded_area = io%write_flooded_area

        open (io_unit_config, file=io%input_directory//'config.nml', status='old', action='read')
        read (io_unit_config, nml=model)
        reservoir_inputs%method = reservoir_method
        settings%et_method = et_method
        settings%soil_method = soil_method
        settings%model_timestep = model_timestep
        io%hotstart_read_mode = hotstart_read_mode
        io%hotstart_write_mode = hotstart_write_mode
        settings%first_subbasin = first_subbasin
        settings%last_subbasin = last_subbasin
        basin%catchment_count = catchment_count
        basin%hru_count = hru_count
        basin%subbasin_count = subbasin_count
        basin%climate_region_count = climate_region_count
        reservoir_inputs%reservoir_substitution_enabled = reservoir_substitution_enabled
        reservoir_inputs%reservoir_count = reservoir_count

        ! Parse start and end simulation dates from strings
        call parse_date_string( &
            & simulation_start, &
            & clock%year, &
            & clock%month, &
            & clock%day, &
            & clock%hour, &
            & clock%minute)
        call parse_date_string( &
            & simulation_end, &
            & i_yr_end, &
            & i_mo_end, &
            & i_day_end, &
            & i_hr_end, &
            & i_min_end)

        ! Compute number of time steps using start/end julian day and hour
        clock%julian_day = calculate_julian_day(clock%year, clock%month, clock%day, clock%hour, clock%minute)
        jday_end = calculate_julian_day(i_yr_end, i_mo_end, i_day_end, i_hr_end, i_min_end)
        settings%timestep_count = calculate_timestep_count(jday_end, clock%julian_day, real(model_timestep, real64)) + 1

        read (io_unit_config, nml=forcing)
        weather_options%use_temperature_timeseries = use_temperature_timeseries
        weather_options%use_radiation_timeseries = use_radiation_timeseries
        weather_options%use_humidity_timeseries = use_humidity_timeseries
        weather_options%use_wind_timeseries = use_wind_timeseries
        weather_options%use_pressure_timeseries = use_pressure_timeseries
        weather_options%monthly_radiation_option = monthly_radiation_option

        ! Pseudo-2D routing remains disabled by the current runtime interface.
        routing_settings%pseudo_2d_enabled = 0
        routing_settings%overland_flow_width = 10.0
        routing_settings%overland_manning_n = 0.1

        read (io_unit_config, nml=routing)
        routing_settings%routing_mode = routing_mode
        routing_settings%thread_count = thread_count
        routing_settings%courant_alpha = courant_alpha

        routing_settings%downstream_water_surface_slope = downstream_boundary_slope
        routing_settings%downstream_water_surface_slope = routing_settings%downstream_water_surface_slope*0.001

        read (io_unit_config, nml=output)
        io%write_discharge = write_discharge
        io%write_water_surface_elevation = write_water_surface_elevation
        io%write_flooded_level = write_flooded_level
        io%write_runoff = write_runoff
        io%write_soil_water = write_soil_water
        io%write_soil_saturation = write_soil_saturation
        io%write_total_water_storage = write_total_water_storage
        io%write_surface_water = write_surface_water
        io%write_evapotranspiration = write_evapotranspiration
        io%write_interception_evaporation = write_interception_evaporation
        io%write_soil_vegetation_evapotranspiration = write_soil_vegetation_evapotranspiration
        io%write_open_water_evaporation = write_open_water_evaporation
        io%write_water_hru_evaporation = write_water_hru_evaporation
        io%write_potential_open_water_evaporation = write_potential_open_water_evaporation
        io%write_groundwater_storage = write_groundwater_storage
        io%write_subsurface_storage = write_subsurface_storage
        io%write_surface_storage = write_surface_storage
        io%write_interception_storage = write_interception_storage
        io%write_groundwater_flux = write_groundwater_flux
        io%write_subsurface_flux = write_subsurface_flux
        io%write_surface_flux = write_surface_flux
        io%write_flooded_area = write_flooded_area

        close (io_unit_config)

        return
    end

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

    end subroutine

end module configuration_io
