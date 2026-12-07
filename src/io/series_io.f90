module series_io

    use, intrinsic :: iso_fortran_env, only: &
        & int32, &
        & real64, &
        & error_unit
    use, intrinsic :: ieee_arithmetic, only: &
        & ieee_is_finite
    use state, only: &
        & origin_year => year, &
        & origin_month => month, &
        & origin_date => day, &
        & origin_hour => hour, &
        & origin_minute => minute
    use date_time, only: &
        & calculate_integer_julian_day, &
        & convert_julian_day_to_calendar
    implicit none
    private
    public :: read_data_line
    public :: numeric_setting, valid_identifier, split_record
    public :: count_tokens
    public :: read_time_series
    public :: validate_series_coverage, read_series_into_bank

contains

    subroutine read_data_line( &
        & input_unit, &
        & line, &
        & found)
        integer, intent(in) :: input_unit
        character(*), intent(out) :: line
        logical, intent(out) :: found
        integer :: status

        found = .false.
        do
            read (input_unit, '(a)', iostat=status) line
            if (is_iostat_end(status)) return
            if (status /= 0) error stop 'Cannot read input text record'
            line = adjustl(line)
            if (len_trim(line) == 0) cycle
            if (line(1:1) == '#') cycle
            found = .true.
            return
        end do
    end subroutine read_data_line

    pure integer function count_tokens( &
        & line) result(count)
        character(*), intent(in) :: line
        integer :: index
        logical :: inside

        count = 0
        inside = .false.
        do index = 1, len_trim(line)
            if (line(index:index) == ' ' .or. iachar(line(index:index)) == 9) then
                inside = .false.
            elseif (.not. inside) then
                count = count + 1
                inside = .true.
            end if
        end do
    end function count_tokens

    subroutine read_time_series( &
        & path, &
        & sample_time, &
        & sample_value, &
        & allow_missing)
        character(*), intent(in) :: path
        real(real64), allocatable, intent(inout) :: sample_time(:)
        real(real64), allocatable, intent(inout) :: sample_value(:)
        logical, optional, intent(in) :: allow_missing
        character(4096) :: line
        character(64) :: value_token
        logical :: missing_allowed
        integer :: kept
        real(real64) :: previous_time
        integer :: input_unit
        integer :: status
        integer :: count
        integer :: index
        integer(int32) :: year
        integer(int32) :: month
        integer(int32) :: day
        integer(int32) :: hour
        integer(int32) :: check_year
        integer(int32) :: check_month
        integer(int32) :: check_day
        integer(int32) :: check_hour
        integer(int32) :: check_minute
        integer(int32) :: julian_day
        integer(int32) :: origin_day
        logical :: found
        real(real64) :: value

        open (newunit=input_unit, file=path, status='old', action='read', iostat=status)
        if (status /= 0) then
            write (error_unit, '(a)') 'Cannot open series: '//trim(path)
            error stop 'Cannot open time series'
        end if
        missing_allowed = .false.
        if (present(allow_missing)) missing_allowed = allow_missing
        count = 0
        do
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            if (.not. found) exit
            count = count + 1
        end do
        if (count < 2 .and. .not. missing_allowed) &
            & error stop 'Time series needs at least two samples including closing coverage'
        rewind (input_unit)
        if (allocated(sample_time)) deallocate (sample_time)
        if (allocated(sample_value)) deallocate (sample_value)
        allocate (sample_time(count))
        allocate (sample_value(count))
        origin_day = calculate_integer_julian_day(origin_year, origin_month, origin_date)
        kept = 0
        previous_time = -huge(0._real64)
        do index = 1, count
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            if (count_tokens(line) /= 5) then
                if (.not. missing_allowed .or. count_tokens(line) /= 4) &
                    & error stop 'Series records require year month day hour value'
            end if
            if (scan(line, ',/*'//achar(34)//achar(39)) /= 0) error stop 'Invalid time series token'
            read (line, *, iostat=status) year, month, day, hour
            if (status /= 0) error stop 'Invalid time series record'
            if (month < 1 .or. month > 12 .or. day < 1 .or. day > 31 .or. hour < 0 .or. hour > 23) &
                & error stop 'Invalid series timestamp'
            julian_day = calculate_integer_julian_day(year, month, day)
            call convert_julian_day_to_calendar( &
                & real(julian_day, real64), &
                & check_year, &
                & check_month, &
                & check_day, &
                & check_hour, &
                & check_minute)
            if (year /= check_year .or. month /= check_month .or. day /= check_day) error stop 'Invalid calendar date'
            sample_time(index) = real(julian_day - origin_day, real64)*86400 + real(hour - origin_hour, real64)*3600 &
                & - real(origin_minute, real64)*60
            if (sample_time(index) <= previous_time) error stop 'Series timestamps must increase strictly'
            previous_time = sample_time(index)
            value_token = 'NA'
            if (count_tokens(line) == 5) read (line, *, iostat=status) year, month, day, hour, value_token
            if (missing_allowed) then
                select case (trim(value_token))
                case ('NA', 'na', 'Na', 'nA')
                    cycle
                end select
            end if
            read (value_token, *, iostat=status) value
            if (status /= 0) error stop 'Invalid time series value'
            if (.not. ieee_is_finite(value)) error stop 'Nonfinite time series value'
            kept = kept + 1
            sample_time(kept) = previous_time
            sample_value(kept) = value
        end do
        sample_time = sample_time(:kept)
        sample_value = sample_value(:kept)
        close (input_unit)
    end subroutine read_time_series

    subroutine validate_series_coverage( &
        & sample_time, &
        & end_time)
        real(real64), intent(in) :: sample_time(:)
        real(real64), intent(in) :: end_time

        if (sample_time(1) > 0 .or. sample_time(size(sample_time)) < end_time) &
            & error stop 'Series does not cover all advanced model intervals'
    end subroutine validate_series_coverage

    subroutine validate_boundary_series( &
        & sample_time, &
        & end_time, &
        & mode)
        use config, only: &
            & series_interpolated, &
            & model_timestep
        real(real64), intent(in) :: sample_time(:)
        real(real64), intent(in) :: end_time
        integer, intent(in) :: mode

        if (mode == series_interpolated) then
            if (size(sample_time) < 2) error stop 'Interpolated boundary needs two valid samples'
            call validate_series_coverage( &
                & sample_time, &
                & end_time)
        else
            if (any(abs(sample_time/model_timestep - anint(sample_time/model_timestep)) > 1.e-8_real64)) &
                & error stop 'Instantaneous boundary timestamps must align with model timesteps'
        end if
    end subroutine validate_boundary_series

    subroutine read_series_into_bank( &
        & path, &
        & bank_time, &
        & bank_value, &
        & offset, &
        & count, &
        & end_time, &
        & boundary_mode)
        character(*), intent(in) :: path
        real(real64), allocatable, intent(inout) :: bank_time(:)
        real(real64), allocatable, intent(inout) :: bank_value(:)
        integer, intent(out) :: offset
        integer, intent(out) :: count
        real(real64), intent(in) :: end_time
        integer, optional, intent(in) :: boundary_mode
        real(real64), allocatable :: sample_time(:)
        real(real64), allocatable :: sample_value(:)

        call read_time_series( &
            & path, &
            & sample_time, &
            & sample_value, &
            & allow_missing=present(boundary_mode))
        if (present(boundary_mode)) then
            call validate_boundary_series( &
                & sample_time, &
                & end_time, &
                & boundary_mode)
        else
            call validate_series_coverage( &
                & sample_time, &
                & end_time)
        end if
        offset = size(bank_time) + 1
        count = size(sample_time)
        bank_time = [bank_time, sample_time]
        bank_value = [bank_value, sample_value]
    end subroutine read_series_into_bank

    function numeric_setting( &
        & field) result(value)
        character(*), intent(in) :: field
        real(real64) :: value
        integer :: status
        if (verify(trim(field), '0123456789+-.eEdD') /= 0) error stop 'Invalid numeric river setting'
        read (field, *, iostat=status) value
        if (status /= 0) error stop 'Invalid numeric river setting'
        if (.not. ieee_is_finite(value)) error stop 'Nonfinite river setting'
    end function numeric_setting

    pure logical function valid_identifier( &
        & identifier) result(valid)
        character(*), intent(in) :: identifier
        character(*), parameter :: characters = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-'

        valid = len(identifier) > 0 .and. len(identifier) <= 64
        valid = valid .and. verify(identifier, characters) == 0
        valid = valid .and. identifier /= '.' .and. identifier /= '..'
    end function valid_identifier
    subroutine split_record( &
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
    end subroutine split_record

end module series_io
