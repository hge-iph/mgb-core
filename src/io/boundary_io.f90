module boundary_io

    use, intrinsic :: iso_fortran_env, only: &
        & real64
    use, intrinsic :: ieee_arithmetic, only: &
        & ieee_is_finite
    use configuration_types, only: &
        & run_settings, &
        & simulation_clock, &
        & io_settings
    use geometry_types, only: &
        & catchment_geometry, &
        & river_geometry
    use river_types, only: &
        & river_parameters
    use river_types, only: &
        & boundary_data, &
        & boundary_discharge, &
        & boundary_stage, &
        & series_constant, &
        & series_instantaneous, &
        & series_interval_mean
    use series_io, only: &
        & read_data_line, &
        & count_tokens, &
        & read_time_series, &
        & validate_series_coverage
    implicit none
    private
    public :: read_boundary_data

contains

    subroutine read_boundary_data( &
        & io, &
        & settings, &
        & clock, &
        & basin, &
        & channels, &
        & river_coefficients, &
        & data)
        type(io_settings), intent(in) :: io
        type(run_settings), intent(in) :: settings
        type(simulation_clock), intent(in) :: clock
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(in) :: river_coefficients
        type(boundary_data), intent(inout) :: data
        character(4096) :: line
        character(4096) :: fields(5)
        integer :: input_unit
        integer :: status
        integer :: boundary_count
        integer :: boundary_index
        integer :: previous_index
        integer :: series_count
        integer :: i_catch
        integer :: i_down
        logical :: found
        real(real64) :: end_time

        if (.not. data%enabled) return
        associate ( &
            & in_dir => io%input_directory, &
            & n_catch => basin%catchment_count, &
            & subbasins => basin%catchment_subbasin, &
            & methods => river_coefficients%routing_method, &
            & downstream => river_coefficients%routing_downstream_catchment)

            open (newunit=input_unit, file=trim(in_dir)//'boundaries.txt', status='old', action='read', iostat=status)
            if (status /= 0) error stop 'Cannot open enabled boundary input boundaries.txt'
            boundary_count = 0
            do
                call read_data_line( &
                    & input_unit, &
                    & line, &
                    & found)
                if (.not. found) exit
                boundary_count = boundary_count + 1
            end do
            rewind (input_unit)
            if (allocated(data%definitions)) deallocate (data%definitions)
            if (allocated(data%series)) deallocate (data%series)
            allocate (data%definitions(boundary_count))
            allocate (data%series(boundary_count))
            series_count = 0
            end_time = real(settings%timestep_count, real64)*real(settings%model_timestep, real64)

            do boundary_index = 1, boundary_count
                call read_data_line( &
                    & input_unit, &
                    & line, &
                    & found)
                if (count_tokens(line) /= 5) &
                    & error stop 'Boundary records require boundary_id catchment condition mode value_or_series'
                call split_boundary_record( &
                    & line, &
                    & fields)
                if (.not. valid_identifier(trim(fields(1)))) error stop 'Invalid boundary identifier'
                data%definitions(boundary_index)%id = trim(fields(1))
                read (fields(2), *, iostat=status) i_catch
                if (status /= 0) error stop 'Invalid boundary catchment'
                if (verify(trim(fields(2)), '0123456789') /= 0) error stop 'Invalid boundary catchment'
                if (i_catch < 1 .or. i_catch > n_catch) error stop 'Boundary catchment is outside the basin'
                if (methods(i_catch) /= 0 .and. methods(i_catch) /= 1) error stop 'Unsupported boundary routing method'
                if (subbasins(i_catch) < settings%first_subbasin .or. subbasins(i_catch) > settings%last_subbasin) &
                    & error stop 'Boundary catchment is outside the active subbasins'
                data%definitions(boundary_index)%catchment = i_catch
                do previous_index = 1, boundary_index - 1
                    if (data%definitions(previous_index)%id == fields(1)) error stop 'Duplicate boundary identifier'
                    if (data%definitions(previous_index)%catchment == i_catch) &
                        & error stop 'Multiple boundary conditions target the same outgoing connection'
                end do
                select case (trim(fields(3)))
                case ('discharge')
                    data%definitions(boundary_index)%condition = boundary_discharge
                case ('stage')
                    data%definitions(boundary_index)%condition = boundary_stage
                    if (downstream(i_catch) >= 0) error stop 'Stage boundary requires an external downstream outlet'
                case default
                    error stop 'Unknown boundary condition; expected discharge or stage'
                end select
                i_down = downstream(i_catch)
                if (i_down > 0) then
                    if (i_down > n_catch) error stop 'Boundary downstream catchment is outside the basin'
                    if (methods(i_down) /= methods(i_catch)) error stop 'Boundary requires the same downstream routing method'
                    if (subbasins(i_down) < settings%first_subbasin .or. subbasins(i_down) > settings%last_subbasin) &
                        & error stop 'Boundary downstream catchment is outside the active subbasins'
                end if
                select case (trim(fields(4)))
                case ('constant')
                    data%definitions(boundary_index)%mode = series_constant
                    if (scan(trim(fields(5)), ',/*'//achar(39)//achar(34)) /= 0) &
                        & error stop 'Invalid boundary constant'
                    read (fields(5), *, iostat=status) data%definitions(boundary_index)%constant_value
                    if (status /= 0) error stop 'Invalid boundary constant'
                    if (.not. ieee_is_finite(data%definitions(boundary_index)%constant_value)) &
                        & error stop 'Nonfinite boundary constant'
                case ('instantaneous', 'interval_mean')
                    if (fields(4) == 'instantaneous') then
                        data%definitions(boundary_index)%mode = series_instantaneous
                    else
                        if (data%definitions(boundary_index)%condition == boundary_stage) &
                            & error stop 'Stage boundary does not accept interval_mean mode'
                        data%definitions(boundary_index)%mode = series_interval_mean
                    end if
                    if (.not. valid_identifier(trim(fields(5)))) error stop 'Invalid boundary series identifier'
                    series_count = series_count + 1
                    data%definitions(boundary_index)%series_index = series_count
                    data%series(series_count)%id = trim(fields(5))
                    call read_time_series( &
                        & trim(in_dir)//'boundary_series/'//trim(fields(5))//'.txt', &
                        & clock, &
                        & data%series(series_count))
                    call validate_series_coverage( &
                        & data%series(series_count), &
                        & end_time)
                case default
                    error stop 'Unknown boundary mode; expected constant, instantaneous or interval_mean'
                end select
                if (methods(i_catch) == 0) then
                    if (data%definitions(boundary_index)%condition /= boundary_discharge) &
                        & error stop 'Muskingum-Cunge supports discharge boundaries only'
                    if (data%definitions(boundary_index)%mode == series_constant) then
                        if (data%definitions(boundary_index)%constant_value < 0) &
                            & error stop 'Muskingum-Cunge boundary discharge must be nonnegative'
                    else
                        if (any(data%series(series_count)%value < 0)) &
                            & error stop 'Muskingum-Cunge boundary discharge must be nonnegative'
                    end if
                end if
            end do
            close (input_unit)
        end associate
    end subroutine read_boundary_data

    pure logical function valid_identifier( &
        & identifier) result(valid)
        character(*), intent(in) :: identifier
        character(*), parameter :: characters = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-'

        valid = len(identifier) > 0 .and. len(identifier) <= 64
        valid = valid .and. verify(identifier, characters) == 0
        valid = valid .and. identifier /= '.' .and. identifier /= '..'
    end function valid_identifier

    subroutine split_boundary_record( &
        & line, &
        & fields)
        character(*), intent(in) :: line
        character(*), intent(out) :: fields(:)
        integer :: field_index
        integer :: first
        integer :: cursor

        fields = ''
        cursor = 1
        do field_index = 1, size(fields)
            do while (cursor <= len_trim(line))
                if (line(cursor:cursor) /= ' ' .and. iachar(line(cursor:cursor)) /= 9) exit
                cursor = cursor + 1
            end do
            first = cursor
            do while (cursor <= len_trim(line))
                if (line(cursor:cursor) == ' ' .or. iachar(line(cursor:cursor)) == 9) exit
                cursor = cursor + 1
            end do
            fields(field_index) = line(first:cursor - 1)
        end do
    end subroutine split_boundary_record

end module boundary_io
