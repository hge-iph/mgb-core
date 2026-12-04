module boundary_io
    use forcing, only: &
        & allocate_boundary_forcing, &
        & outlet_index, &
        & outlet_slope, &
        & outlet_offset
    use config, only: &
        & routing_method, &
        & downstream_water_surface_slope
    use parameters, only: routing_downstream_catchment
    use attributes, only: catchment_subbasin
    use config, only: &
        & boundaries_enabled, &
        & assimilation_timescale_fraction, &
        & boundary_discharge, &
        & boundary_stage, &
        & catchment_count, &
        & first_subbasin, &
        & input_directory, &
        & last_subbasin, &
        & model_timestep, &
        & series_instantaneous, &
        & series_interpolated, &
        & timestep_count
    use forcing, only: &
        & boundary_catchment, &
        & boundary_condition, &
        & boundary_id, &
        & boundary_index_by_catchment, &
        & boundary_timescale, &
        & boundary_proportional_gain, &
        & boundary_mode, &
        & boundary_series_count, &
        & boundary_series_index, &
        & boundary_series_offset, &
        & boundary_series_time, &
        & boundary_series_value
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite

    use, intrinsic :: iso_fortran_env, only: &
        & real64
    use series_io, only: &
        & count_tokens, &
        & read_series_into_bank
    implicit none
    private
    public :: read_boundary_data

contains
    subroutine read_boundary_data
        character(4096) :: line
        character(4096) :: fields(8)
        logical :: downstream
        logical :: kp_column
        integer :: input_unit
        integer :: status
        integer :: boundary_count
        integer :: boundary_index
        integer :: previous_index
        integer :: series_count
        integer :: i_catch
        integer :: field_count
        logical :: found
        real(real64) :: end_time

        if (boundaries_enabled /= 1) return

        open (newunit=input_unit, file=trim(input_directory)//'boundaries.txt', status='old', action='read', iostat=status)
        if (status /= 0) error stop 'Cannot open enabled boundary input boundaries.txt'
        boundary_count = 0
        kp_column = .false.
        do
            call read_boundary_record( &
                & input_unit, &
                & line, &
                & found, &
                & kp_column)
            if (.not. found) exit
            boundary_count = boundary_count + 1
        end do
        rewind (input_unit)
        kp_column = .false.
        call allocate_boundary_forcing( &
            & boundary_count)
        series_count = 0
        end_time = real(timestep_count, real64)*real(model_timestep, real64)

        do boundary_index = 1, boundary_count
            call read_boundary_record( &
                & input_unit, &
                & line, &
                & found, &
                & kp_column)
            field_count = count_tokens(line)
            if (field_count < 5 .or. field_count > 8) error stop 'Invalid boundary record length'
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
            downstream = fields(3) == 'downstream'
            if (downstream .or. fields(3) == 'prescription') then
                fields(3:7) = fields(4:8)
                field_count = field_count - 1
            end if
            if (downstream) then
                if (routing_downstream_catchment(i_catch) >= 0 .or. routing_method(i_catch) /= 1) &
                    & error stop 'Downstream condition requires an active inertial outlet'
                if (outlet_index(i_catch) /= 0) error stop 'Duplicate downstream condition'
                outlet_index(i_catch) = boundary_index
            else
                if (field_count == 7 .and. .not. kp_column) &
                    & error stop 'Observation flow limits are retired; a proportional gain requires the kp column header'
                if (field_count < 5 .or. field_count > 7) error stop 'Invalid observation record length'
                if (boundary_index_by_catchment(i_catch) /= 0) error stop 'Multiple observations target the same catchment'
                boundary_index_by_catchment(i_catch) = boundary_index
            end if
            boundary_catchment(boundary_index) = i_catch
            do previous_index = 1, boundary_index - 1
                if (boundary_id(previous_index) == fields(1)) error stop 'Duplicate boundary identifier'
            end do
            if (downstream) then
                outlet_slope(boundary_index) = downstream_water_surface_slope
                if (field_count == 4 .or. field_count == 7) then
                    select case (trim(fields(field_count - 1)))
                    case ('bankfull')
                        outlet_slope(boundary_index) = 0
                        outlet_offset(boundary_index) = numeric_setting(fields(field_count))
                    case ('slope')
                        outlet_slope(boundary_index) = numeric_setting(fields(field_count))*0.001_real64
                        if (outlet_slope(boundary_index) <= 0) error stop 'Outlet slope must be positive'
                    case default
                        error stop 'Expected bankfull offset or slope in downstream definition'
                    end select
                elseif (field_count /= 5) then
                    error stop 'Invalid downstream boundary fields'
                end if
                write (*, *) 'Outlet ', i_catch, ' ', trim(fields(3)), ' ', trim(fields(4)), &
                    & ' fallback slope (m/m), bankfull offset (m): ', &
                    & outlet_slope(boundary_index), outlet_offset(boundary_index)
                if (field_count == 4) cycle
                field_count = 5
            end if
            select case (trim(fields(3)))
            case ('discharge')
                boundary_condition(boundary_index) = boundary_discharge
            case ('stage')
                boundary_condition(boundary_index) = boundary_stage
            case default
                error stop 'Unknown boundary condition; expected discharge or stage'
            end select
            boundary_timescale(boundary_index) = model_timestep
            if (.not. downstream) boundary_timescale(boundary_index) = assimilation_timescale_fraction*model_timestep
            if (field_count >= 6) then
                boundary_timescale(boundary_index) = numeric_setting(fields(6))
                if (boundary_timescale(boundary_index) <= 0) error stop 'Observation timescale must be positive'
            end if
            if (.not. ieee_is_finite(boundary_timescale(boundary_index)) .or. boundary_timescale(boundary_index) <= 0) &
                & error stop 'Observation timescale must be finite and positive'
            if (.not. downstream .and. boundary_condition(boundary_index) == boundary_discharge) &
                & boundary_proportional_gain(boundary_index) = 4.0_real64
            if (.not. downstream .and. field_count == 7) then
                boundary_proportional_gain(boundary_index) = numeric_setting(fields(7))
                if (boundary_proportional_gain(boundary_index) < 0) error stop 'Proportional gain must be nonnegative'
                if (boundary_condition(boundary_index) /= boundary_discharge .and. &
                    & boundary_proportional_gain(boundary_index) /= 0) &
                    & error stop 'Proportional gain applies to discharge observations'
            end if
            select case (trim(fields(4)))
            case ('instantaneous', 'interpolated')
                boundary_mode(boundary_index) = series_instantaneous
                if (fields(4) == 'interpolated') boundary_mode(boundary_index) = series_interpolated
                if (.not. valid_identifier(trim(fields(5)))) error stop 'Invalid boundary series identifier'
                series_count = series_count + 1
                boundary_series_index(boundary_index) = series_count
                call read_series_into_bank( &
                    & trim(input_directory)//'boundary_series/'//trim(fields(5))//'.txt', &
                    & boundary_series_time, &
                    & boundary_series_value, &
                    & boundary_series_offset(series_count), &
                    & boundary_series_count(series_count), &
                    & end_time, &
                    & boundary_mode(boundary_index))
            case default
                error stop 'Unknown boundary mode; expected instantaneous or interpolated'
            end select
        end do
        close (input_unit)
    end subroutine read_boundary_data

    subroutine read_boundary_record( &
        & input_unit, &
        & line, &
        & found, &
        & kp_column)
        integer, intent(in) :: input_unit
        character(*), intent(out) :: line
        logical, intent(out) :: found
        logical, intent(inout) :: kp_column
        character(4096) :: fields(8)
        integer :: status
        integer :: field_count

        found = .false.
        do
            read (input_unit, '(a)', iostat=status) line
            if (is_iostat_end(status)) return
            if (status /= 0) error stop 'Cannot read boundary text record'
            line = adjustl(line)
            if (len_trim(line) == 0) cycle
            if (line(1:1) == '#') then
                line = adjustl(line(2:))
                call split_boundary_record( &
                    & line, &
                    & fields)
                if (fields(1) == 'boundary_id') then
                    kp_column = .false.
                    if (any(fields == 'kp')) then
                        field_count = count_tokens(line)
                        if (fields(3) == 'role') then
                            fields(3:7) = fields(4:8)
                            field_count = field_count - 1
                        end if
                        if (field_count /= 7 .or. any(fields(1:7) /= [character(32) :: &
                            & 'boundary_id', 'catchment', 'condition', 'mode', 'series_id', 'timescale_seconds', 'kp'])) &
                            & error stop 'Expected boundary header ending in timescale_seconds kp'
                        kp_column = .true.
                    end if
                end if
                cycle
            end if
            found = .true.
            return
        end do
    end subroutine read_boundary_record

    function numeric_setting( &
        & field) result(value)
        character(*), intent(in) :: field
        real(real64) :: value
        integer :: status
        if (verify(trim(field), '0123456789+-.eEdD') /= 0) error stop 'Invalid numeric observation setting'
        read (field, *, iostat=status) value
        if (status /= 0) error stop 'Invalid numeric observation setting'
        if (.not. ieee_is_finite(value)) error stop 'Nonfinite observation setting'
    end function numeric_setting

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
