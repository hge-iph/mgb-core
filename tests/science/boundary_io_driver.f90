program boundary_io_driver
    use, intrinsic :: iso_fortran_env, only: &
        & real64
    use configuration_types, only: &
        & io_settings, &
        & run_settings, &
        & simulation_clock
    use geometry_types, only: &
        & catchment_geometry, &
        & river_geometry, &
        & allocate_catchment_geometry, &
        & allocate_river_geometry
    use river_types, only: &
        & river_parameters, &
        & allocate_river_parameters
    use river_types, only: &
        & boundary_data
    use river_channel_routing, only: validate_routing_boundaries
    use boundary_io, only: &
        & read_boundary_data
    implicit none
    type(io_settings) :: io
    type(run_settings) :: settings
    type(simulation_clock) :: clock
    type(catchment_geometry) :: basin
    type(river_geometry) :: channels
    type(river_parameters) :: coefficients
    type(boundary_data) :: data
    character(1024) :: directory
    character(32) :: option

    call get_command_argument(1, directory)
    call get_command_argument(2, option)
    io%input_directory = trim(directory)//'/'
    data%enabled = option /= 'disabled'
    settings%timestep_count = 2
    settings%model_timestep = 3600
    settings%first_subbasin = 1
    settings%last_subbasin = 1
    clock%year = 2020
    clock%month = 1
    clock%day = 1
    clock%hour = 0
    clock%minute = 0
    if (option == 'minute_origin') clock%minute = 30
    call allocate_catchment_geometry( &
        & basin, &
        & 4, &
        & 1, &
        & 2)
    call allocate_river_geometry( &
        & channels, &
        & 4)
    call allocate_river_parameters( &
        & coefficients, &
        & 4)
    basin%catchment_count = 4
    basin%catchment_subbasin = [1, 1, 2, 1]
    coefficients%routing_method = [1, 1, 1, 0]
    coefficients%routing_downstream_catchment = [2, -1, -1, -1]
    if (option == 'unsupported_method') coefficients%routing_method(4) = 2
    if (option == 'mixed_downstream') coefficients%routing_downstream_catchment(1) = 4
    if (option == 'inactive_downstream') coefficients%routing_downstream_catchment(1) = 3
    coefficients%area_table = 19
    coefficients%stage_table = 23
    coefficients%volume_table = 29
    channels%bankfull_depth = 31
    call read_boundary_data( &
        & io, &
        & settings, &
        & clock, &
        & basin, &
        & channels, &
        & coefficients, &
        & data)
    call validate_routing_boundaries( &
        & coefficients, &
        & data)
    if (any(coefficients%area_table /= 19) .or. any(coefficients%stage_table /= 23) &
        & .or. any(coefficients%volume_table /= 29) .or. any(channels%bankfull_depth /= 31)) &
        & error stop 'Boundary IO changed hydraulic geometry'
    if (coefficients%routing_downstream_catchment(1) /= 2) error stop 'Boundary IO changed connectivity'
    if (.not. data%enabled) then
        if (allocated(data%definitions)) error stop 'Disabled boundary IO allocated input data'
        stop
    end if
    write (*, '(a,i0)') 'Loaded boundaries: ', size(data%definitions)
    if (size(data%definitions) > 0) then
        if (data%definitions(1)%series_index > 0) then
            write (*, '(a,f12.1)') 'First series time: ', data%series(1)%time(1)
        end if
    end if
end program boundary_io_driver
