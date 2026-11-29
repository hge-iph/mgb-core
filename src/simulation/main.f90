! Read model inputs, initialize state, run the simulation, and release resources.

program mgb_model

    use, intrinsic :: iso_fortran_env, only: int32, real64
    use configuration_io, only: &
        & read_model_configuration
    use log_io, only: &
        & close_model_log, &
        & open_model_log
    use runner, only: &
        & prepare_simulation, &
        & run_simulation

    use configuration_types, only: &
        & run_settings, &
        & simulation_clock, &
        & io_settings, &
        & allocate_io_settings
    use geometry_types, only: &
        & catchment_geometry, &
        & river_geometry, &
        & allocate_catchment_geometry, &
        & allocate_river_geometry
    use meteorology_types, only: &
        & meteorological_options, &
        & atmospheric_forcing, &
        & allocate_atmospheric_forcing
    use land_types, only: &
        & soil_parameters, &
        & vegetation_parameters, &
        & catchment_parameters, &
        & soil_state, &
        & canopy_state, &
        & catchment_state, &
        & evapotranspiration_memory, &
        & allocate_soil_parameters, &
        & allocate_vegetation_parameters, &
        & allocate_catchment_parameters, &
        & allocate_soil_state, &
        & allocate_canopy_state, &
        & allocate_catchment_state
    use river_types, only: &
        & routing_options, &
        & river_parameters, &
        & river_boundaries, &
        & land_river_exchange, &
        & river_state, &
        & allocate_river_parameters, &
        & allocate_river_boundaries, &
        & allocate_land_river_exchange, &
        & allocate_river_state
    use reservoir_types, only: &
        & reservoir_data, &
        & allocate_reservoir_data
    use diagnostics_types, only: &
        & water_diagnostics, &
        & output_buffers, &
        & allocate_water_diagnostics, &
        & allocate_output_buffers
    use file_units, only: &
        & io_unit_log

    implicit none
    type(run_settings) :: settings
    type(simulation_clock) :: clock
    type(io_settings) :: io
    type(catchment_geometry) :: basin
    type(river_geometry) :: channels
    type(meteorological_options) :: weather_options
    type(atmospheric_forcing) :: weather
    type(soil_parameters) :: soil_coefficients
    type(vegetation_parameters) :: vegetation
    type(catchment_parameters) :: catchment_coefficients
    type(soil_state) :: soil_storage
    type(canopy_state) :: canopy
    type(catchment_state) :: stores
    type(routing_options) :: routing_settings
    type(river_parameters) :: river_coefficients
    type(river_boundaries) :: boundaries
    type(land_river_exchange) :: exchange
    type(river_state) :: hydraulics
    type(reservoir_data) :: reservoir_inputs
    type(water_diagnostics) :: diagnostics
    type(output_buffers) :: outputs
    type(evapotranspiration_memory) :: et_memory

    !States that non declared variables cannot be used
    real(real64) elapsed_time
    ! Processing time in seconds.
    integer(int32) :: clock_start
    integer(int32) :: clock_end
    integer(int32) :: clock_rate
    integer(int32) :: clock_max
    integer(int32) :: clock_ticks
    character(8) :: noninteractive_env
    logical :: noninteractive
    !  Statements used to calculate the processing time

    call system_clock(count=clock_start, count_rate=clock_rate, count_max=clock_max)
    noninteractive = .false.
    noninteractive_env = ''
    call get_environment_variable('MGB_NONINTERACTIVE', noninteractive_env)
    if (trim(adjustl(noninteractive_env)) == '1') noninteractive = .true.

    !   Input and output directories and log file
    io%input_directory = trim(adjustl(('./input/')))
    io%output_directory = trim(adjustl(('./output/')))
    io%hotstart_input_directory = trim(adjustl(('./hotstart/')))

    call open_model_log( &
        & io)
    !output file with simulation LOG

    write (*, *) 'Modelo Hidrologico de Grandes Bacias: MGB v2'
    write (io_unit_log, *) 'Modelo Hidrologico de Grandes Bacias: MGB v2'

    write (*, *) 'Reading config.nml file...'
    write (io_unit_log, *) 'Reading config.nml file...'

    !Suboutine that reads the model main input files with the running main information
    call read_model_configuration( &
        & settings, &
        & clock, &
        & io, &
        & basin, &
        & weather_options, &
        & routing_settings, &
        & reservoir_inputs)

    write (*, *) 'Allocating variables...'
    write (io_unit_log, *) 'Allocating variables...'
    call allocate_io_settings( &
        & io, &
        & settings%timestep_count)

    call allocate_catchment_geometry( &
        & basin, &
        & basin%catchment_count, &
        & basin%hru_count, &
        & basin%subbasin_count)

    call allocate_river_geometry( &
        & channels, &
        & basin%catchment_count)

    call allocate_atmospheric_forcing( &
        & weather, &
        & basin%catchment_count)

    call allocate_soil_parameters( &
        & soil_coefficients, &
        & basin%hru_count, &
        & basin%subbasin_count)

    call allocate_vegetation_parameters( &
        & vegetation, &
        & basin%climate_region_count, &
        & basin%hru_count)

    call allocate_catchment_parameters( &
        & catchment_coefficients, &
        & basin%catchment_count, &
        & basin%subbasin_count)

    call allocate_soil_state( &
        & soil_storage, &
        & basin%catchment_count, &
        & basin%hru_count)

    call allocate_canopy_state( &
        & canopy, &
        & basin%catchment_count, &
        & basin%hru_count)

    call allocate_catchment_state( &
        & stores, &
        & basin%catchment_count)

    call allocate_river_parameters( &
        & river_coefficients, &
        & basin%catchment_count)

    call allocate_river_boundaries( &
        & boundaries, &
        & basin%catchment_count, &
        & boundaries%substitution_count, &
        & settings%timestep_count)

    call allocate_land_river_exchange( &
        & exchange, &
        & basin%catchment_count)

    call allocate_river_state( &
        & hydraulics, &
        & basin%catchment_count)

    call allocate_reservoir_data( &
        & reservoir_inputs, &
        & basin%catchment_count)

    call allocate_water_diagnostics( &
        & diagnostics, &
        & basin%catchment_count, &
        & basin%hru_count)

    call allocate_output_buffers( &
        & outputs, &
        & basin%catchment_count)

    call prepare_simulation( &
        & settings, &
        & io, &
        & basin, &
        & channels, &
        & weather_options, &
        & weather, &
        & soil_coefficients, &
        & vegetation, &
        & catchment_coefficients, &
        & routing_settings, &
        & river_coefficients, &
        & boundaries)

    !  Ask for verification
    !  Informs the model general setup
    write (io_unit_log, *) 'Input data reading process ended'
    write (io_unit_log, *) ''
    write (io_unit_log, '(A30,I8)') 'Number of catchments:', basin%catchment_count
    write (io_unit_log, '(A30,I8)') 'Number of subbasins:', basin%subbasin_count
    write (io_unit_log, '(A30,I8)') 'Number of HRUs:', basin%hru_count
    write (io_unit_log, '(A30,I6,"-",I2.2,"-",I2.2," ",I2.2,":",I2.2)') 'Start date:', clock%year, clock%month, &
        & clock%day, clock%hour, clock%minute
    write (io_unit_log, '(A30,F16.2)') 'Time step (s):', settings%model_timestep
    write (io_unit_log, '(A30,I8)') 'Number of time steps:', settings%timestep_count
    write (io_unit_log, '(A30,I8)') 'Number of substitution gauges:', boundaries%substitution_count
    write (io_unit_log, '(A30,I8)') 'Number of climate regions:', basin%climate_region_count
    write (io_unit_log, '(A30,2I8)') 'first_subbasin / last_subbasin:', settings%first_subbasin, settings%last_subbasin
    write (io_unit_log, *) ''
    write (io_unit_log, *), 'monthly_radiation_option (0=sun.hours; 1=sun.perc; 2=radiation):'
    write (io_unit_log, '(A30,I8)') 'monthly_radiation_option:', weather_options%monthly_radiation_option
    write (io_unit_log, '(A40,I8)') 'reservoir_substitution_enabled (0=no; 1=yes):', reservoir_inputs%reservoir_substitution_enabled
    write (io_unit_log, '(A40,I8)') 'routing_mode (0=Muskingum; 1=inertial):', routing_settings%routing_mode
    write (io_unit_log, '(A40,I8)') 'thread_count:', routing_settings%thread_count
    write (io_unit_log, '(A40,I8)') 'Pseudo 2D routing Flag (0=no; 1=yes):', routing_settings%pseudo_2d_enabled
    write (io_unit_log, '(A40,I8)') 'hotstart_read_mode (0=no; 1=yes):', io%hotstart_read_mode
    write (io_unit_log, '(A40,I8)') 'hotstart_write_mode (0=no; 1=yes):', io%hotstart_write_mode
    write (io_unit_log, '(A40,F10.2)') 'courant_alpha:', routing_settings%courant_alpha
    write (io_unit_log, '(A40,F10.6)') 'downstream boundary slope (m/m):', &
        & routing_settings%downstream_water_surface_slope
    write (io_unit_log, *) ''
    write (io_unit_log, *) 'PLEASE VERIFY INPUT INFORMATION AND PRESS ENTER TO START RUN...'
    write (io_unit_log, *) ''

    write (*, *) 'Input data reading process ended'
    write (*, *) ''
    write (*, '(A30,I8)') 'Number of catchments:', basin%catchment_count
    write (*, '(A30,I8)') 'Number of subbasins:', basin%subbasin_count
    write (*, '(A30,I8)') 'Number of HRUs:', basin%hru_count
    write (*, '(A30,I6,"-",I2.2,"-",I2.2," ",I2.2,":",I2.2)') 'Start date:', clock%year, clock%month, &
        & clock%day, clock%hour, clock%minute
    write (*, '(A30,F16.2)') 'Time step (s):', settings%model_timestep
    write (*, '(A30,I8)') 'Number of time steps:', settings%timestep_count
    write (*, '(A30,I8)') 'Number of substitution gauges:', boundaries%substitution_count
    write (*, '(A30,I8)') 'Number of climate regions:', basin%climate_region_count
    write (*, '(A30,2I8)') 'first_subbasin / last_subbasin:', settings%first_subbasin, settings%last_subbasin
    write (*, *)
    write (*, *), 'monthly radiation option (0=sun.hours; 1=sun.perc; 2=radiation):'
    write (*, '(A30,I8)') 'monthly radiation option:', weather_options%monthly_radiation_option
    write (*, *)
    write (*, '(A40,I8)') 'reservoir substitution_enabled (0=no; 1=yes):', reservoir_inputs%reservoir_substitution_enabled
    write (*, '(A40,I8)') 'routing mode (0=Muskingum; 1=inertial):', routing_settings%routing_mode
    write (*, '(A40,I8)') 'thread count:', routing_settings%thread_count
    write (*, '(A40,I8)') 'hotstart read mode (0=no; 1=yes):', io%hotstart_read_mode
    write (*, '(A40,I8)') 'hotstart write mode (0=no; 1=yes):', io%hotstart_write_mode
    write (*, '(A40,F10.2)') 'courant alpha:', routing_settings%courant_alpha
    write (*, '(A40,F10.6)') 'downstream boundary slope (m/m):', routing_settings%downstream_water_surface_slope
    write (*, *)
    if (noninteractive) then
        write (*, *) 'NON-INTERACTIVE MODE ENABLED. STARTUP CONFIRMATION SKIPPED.'
        write (io_unit_log, *) 'NON-INTERACTIVE MODE ENABLED. STARTUP CONFIRMATION SKIPPED.'
    else
        write (*, *) 'PLEASE VERIFY INPUT INFORMATION AND PRESS ENTER TO START RUN...'
        write (*, *) ''
        write (*, *) 'REMEMBER THAT RESULT FILES WILL BE OVERWRITTEN. ARE YOU SURE?'
        read (*, *)
    end if

    write (*, *) 'SIMULATION MODE'
    !Warns about the chosen mode
    write (io_unit_log, *) 'SIMULATION MODE'
    !Warns about the chosen mode
    call run_simulation( &
        & settings, &
        & clock, &
        & io, &
        & basin, &
        & channels, &
        & weather_options, &
        & weather, &
        & soil_coefficients, &
        & vegetation, &
        & catchment_coefficients, &
        & soil_storage, &
        & canopy, &
        & stores, &
        & routing_settings, &
        & river_coefficients, &
        & boundaries, &
        & exchange, &
        & hydraulics, &
        & reservoir_inputs, &
        & diagnostics, &
        & outputs, &
        & et_memory)

    !  After running the model, finish the time count, close all files, and clean all variables

    ! End of closings and cleanings

    ! Inform the user that the model run is over and informations about total processing time

    write (*, *) 'MGB MODEL ENDED SUCCESSFULLY'
    write (io_unit_log, *) 'MGB MODEL ENDED SUCCESSFULLY'
    print *, char(7)
    call system_clock(count=clock_end)
    if (clock_end >= clock_start) then
        clock_ticks = clock_end - clock_start
    else
        clock_ticks = (clock_max - clock_start + 1) + clock_end
    end if
    elapsed_time = real(clock_ticks, real64)/real(clock_rate, real64)
    write (*, *) 'TOTAL TIME:', elapsed_time/60., 'MINUTES'
    write (io_unit_log, *) 'TOTAL TIME:', elapsed_time/60., 'MINUTES'

    if (noninteractive) then
        write (*, *) 'NON-INTERACTIVE MODE ENABLED. EXIT PROMPT SKIPPED.'
        write (io_unit_log, *) 'NON-INTERACTIVE MODE ENABLED. EXIT PROMPT SKIPPED.'
    else
        write (*, *) 'PRESS ENTER TO CLOSE...'
        write (io_unit_log, *) 'PRESS ENTER TO CLOSE...'
    end if

    call close_model_log

    if (.not. noninteractive) then
        read (*, *)
    end if

end
