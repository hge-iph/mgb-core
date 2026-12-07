module assimilation_io
    use config, only: &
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
    use attributes, only: catchment_subbasin
    use series_io, only: &
        & read_data_line, &
        & split_record, &
        & numeric_setting, &
        & valid_identifier, &
        & count_tokens, &
        & read_series_into_bank
    use, intrinsic :: iso_fortran_env, only: real64
    use forcing, only: &
        & allocate_assimilation_forcing, &
        & assimilation_id, &
        & assimilation_catchment, &
        & assimilation_condition, &
        & assimilation_mode, &
        & assimilation_series_index, &
        & assimilation_series_count, &
        & assimilation_series_offset, &
        & assimilation_series_time, &
        & assimilation_series_value
    use config, only: assimilation_enabled
    use forcing, only: &
        & assimilation_index_by_catchment, &
        & assimilation_proportional_gain
    implicit none
    private
    public :: read_assimilation_data
contains
    subroutine read_assimilation_data
        character(4096) :: line
        character(4096) :: fields(8)
        integer :: input_unit
        integer :: status
        integer :: count
        integer :: index
        integer :: previous
        integer :: i_catch
        integer :: field_count
        logical :: found
        real(real64) :: end_time
        logical :: kp_column
        if (assimilation_enabled /= 1) return
        open (newunit=input_unit, file=trim(input_directory)//'assimilation.txt', status='old', action='read', iostat=status)
        if (status /= 0) error stop 'Cannot open enabled assimilation input assimilation.txt'
        count = 0
        do
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            if (.not. found) exit
            count = count + 1
        end do
        rewind (input_unit)
        call allocate_assimilation_forcing( &
            & count)
        end_time = real(timestep_count, real64)*real(model_timestep, real64)
        kp_column = .false.
        do index = 1, count
            call read_assimilation_record( &
                & input_unit, &
                & line, &
                & found, &
                & kp_column)
            field_count = count_tokens(line)
            if (field_count < 5 .or. field_count > 6) &
                & error stop 'Assimilation records require site_id catchment condition mode series_id [kp]'
            call split_record( &
                & line, &
                & fields)
            if (field_count == 6 .and. .not. kp_column) error stop 'A proportional gain requires the kp column header'
            if (.not. valid_identifier(trim(fields(1)))) error stop 'Invalid river identifier'
            read (fields(2), *, iostat=status) i_catch
            if (status /= 0) error stop 'Invalid river catchment'
            if (verify(trim(fields(2)), '0123456789') /= 0) error stop 'Invalid river catchment'
            if (i_catch < 1 .or. i_catch > catchment_count) error stop 'River catchment is outside the basin'
            if (catchment_subbasin(i_catch) < first_subbasin .or. catchment_subbasin(i_catch) > last_subbasin) &
                & error stop 'River catchment is outside the active subbasins'
            if (assimilation_index_by_catchment(i_catch) /= 0) error stop 'Multiple observations target the same catchment'
            assimilation_index_by_catchment(i_catch) = index
            assimilation_id(index) = fields(1)
            assimilation_catchment(index) = i_catch
            do previous = 1, index - 1
                if (assimilation_id(previous) == fields(1)) error stop 'Duplicate assimilation identifier'
            end do
            select case (trim(fields(3)))
            case ('discharge')
                assimilation_condition(index) = boundary_discharge
            case ('stage')
                assimilation_condition(index) = boundary_stage
            case default
                error stop 'Unknown river condition; expected discharge or stage'
            end select
            select case (trim(fields(4)))
            case ('instantaneous')
                assimilation_mode(index) = series_instantaneous
            case ('interpolated')
                assimilation_mode(index) = series_interpolated
            case default
                error stop 'Unknown river mode; expected instantaneous or interpolated'
            end select
            if (.not. valid_identifier(trim(fields(5)))) error stop 'Invalid river series identifier'
            assimilation_series_index(index) = index
            call read_series_into_bank( &
                & trim(input_directory)//'assimilation_series/'//trim(fields(5))//'.txt', &
                & assimilation_series_time, &
                & assimilation_series_value, &
                & assimilation_series_offset(index), &
                & assimilation_series_count(index), &
                & end_time, &
                & assimilation_mode(index))
            if (assimilation_condition(index) == boundary_stage) assimilation_proportional_gain(index) = 0
            if (field_count == 6) then
                assimilation_proportional_gain(index) = numeric_setting(fields(6))
                if (assimilation_proportional_gain(index) < 0) error stop 'Proportional gain must be nonnegative'
                if (assimilation_condition(index) == boundary_stage .and. assimilation_proportional_gain(index) /= 0) &
                    & error stop 'Proportional gain applies to discharge observations'
            end if
        end do
        close (input_unit)
    end subroutine read_assimilation_data
    subroutine read_assimilation_record( &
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
        found = .false.
        do
            read (input_unit, '(a)', iostat=status) line
            if (is_iostat_end(status)) return
            if (status /= 0) error stop 'Cannot read assimilation text record'
            line = adjustl(line)
            if (len_trim(line) == 0) cycle
            if (line(1:1) == '#') then
                line = adjustl(line(2:))
                call split_record( &
                    & line, &
                    & fields)
                if (fields(1) == 'site_id') then
                    kp_column = .false.
                    if (count_tokens(line) /= 5 .and. count_tokens(line) /= 6) error stop 'Invalid assimilation header'
                    if (any(fields(1:5) /= [character(32) :: 'site_id', 'catchment', 'condition', 'mode', 'series_id'])) &
                        & error stop 'Invalid assimilation header'
                    if (count_tokens(line) == 6) then
                        if (fields(6) /= 'kp') error stop 'Assimilation settings are global; expected kp column'
                        kp_column = .true.
                    end if
                end if
                cycle
            end if
            found = .true.
            return
        end do
    end subroutine read_assimilation_record
end module assimilation_io
