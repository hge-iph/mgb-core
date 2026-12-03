module boundary_io
    use forcing, only: allocate_boundary_forcing
    use attributes, only: catchment_subbasin
    use config, only: &
        & boundaries_enabled, &
        & boundary_discharge, &
        & boundary_stage, &
        & catchment_count, &
        & first_subbasin, &
        & input_directory, &
        & last_subbasin, &
        & model_timestep, &
        & routing_method, &
        & series_constant, &
        & series_instantaneous, &
        & series_interval_mean, &
        & timestep_count
    use forcing, only: &
        & boundary_catchment, &
        & boundary_condition, &
        & boundary_constant_value, &
        & boundary_id, &
        & boundary_mode, &
        & boundary_series_count, &
        & boundary_series_index, &
        & boundary_series_offset, &
        & boundary_series_time, &
        & boundary_series_value
    use parameters, only: routing_downstream_catchment

    use, intrinsic :: iso_fortran_env, only: &
        & real64
    use, intrinsic :: ieee_arithmetic, only: &
        & ieee_is_finite
    use series_io, only: &
        & read_data_line, &
        & count_tokens, &
        & read_series_into_bank
    implicit none
    private
    public :: read_boundary_data

contains
    subroutine read_boundary_data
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

        if (boundaries_enabled /= 1) return

        open (newunit=input_unit, file=trim(input_directory)//'boundaries.txt', status='old', action='read', iostat=status)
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
        call allocate_boundary_forcing( &
            & boundary_count)
        series_count = 0
        end_time = real(timestep_count, real64)*real(model_timestep, real64)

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
            boundary_id(boundary_index) = trim(fields(1))
            read (fields(2), *, iostat=status) i_catch
            if (status /= 0) error stop 'Invalid boundary catchment'
            if (verify(trim(fields(2)), '0123456789') /= 0) error stop 'Invalid boundary catchment'
            if (i_catch < 1 .or. i_catch > catchment_count) error stop 'Boundary catchment is outside the basin'
            if (catchment_subbasin(i_catch) < first_subbasin .or. catchment_subbasin(i_catch) > last_subbasin) &
                & error stop 'Boundary catchment is outside the active subbasins'
            boundary_catchment(boundary_index) = i_catch
            do previous_index = 1, boundary_index - 1
                if (boundary_id(previous_index) == fields(1)) error stop 'Duplicate boundary identifier'
                if (boundary_catchment(previous_index) == i_catch) &
                    & error stop 'Multiple boundary conditions target the same outgoing connection'
            end do
            select case (trim(fields(3)))
            case ('discharge')
                boundary_condition(boundary_index) = boundary_discharge
            case ('stage')
                boundary_condition(boundary_index) = boundary_stage
                if (routing_downstream_catchment(i_catch) >= 0) error stop &
                    & 'Stage boundary requires an external downstream outlet'
            case default
                error stop 'Unknown boundary condition; expected discharge or stage'
            end select
            i_down = routing_downstream_catchment(i_catch)
            if (i_down > 0) then
                if (i_down > catchment_count) error stop 'Boundary downstream catchment is outside the basin'
                if (routing_method(i_down) /= routing_method(i_catch)) error stop &
                    & 'Boundary requires the same downstream routing method'
                if (catchment_subbasin(i_down) < first_subbasin .or. catchment_subbasin(i_down) > last_subbasin) &
                    & error stop 'Boundary downstream catchment is outside the active subbasins'
            end if
            select case (trim(fields(4)))
            case ('constant')
                boundary_mode(boundary_index) = series_constant
                if (scan(trim(fields(5)), ',/*'//achar(39)//achar(34)) /= 0) &
                    & error stop 'Invalid boundary constant'
                read (fields(5), *, iostat=status) boundary_constant_value(boundary_index)
                if (status /= 0) error stop 'Invalid boundary constant'
                if (.not. ieee_is_finite(boundary_constant_value(boundary_index))) &
                    & error stop 'Nonfinite boundary constant'
            case ('instantaneous', 'interval_mean')
                if (fields(4) == 'instantaneous') then
                    boundary_mode(boundary_index) = series_instantaneous
                else
                    if (boundary_condition(boundary_index) == boundary_stage) &
                        & error stop 'Stage boundary does not accept interval_mean mode'
                    boundary_mode(boundary_index) = series_interval_mean
                end if
                if (.not. valid_identifier(trim(fields(5)))) error stop 'Invalid boundary series identifier'
                series_count = series_count + 1
                boundary_series_index(boundary_index) = series_count
                call read_series_into_bank( &
                    & trim(input_directory)//'boundary_series/'//trim(fields(5))//'.txt', &
                    & boundary_series_time, &
                    & boundary_series_value, &
                    & boundary_series_offset(series_count), &
                    & boundary_series_count(series_count), &
                    & end_time)
            case default
                error stop 'Unknown boundary mode; expected constant, instantaneous or interval_mean'
            end select
        end do
        close (input_unit)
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
