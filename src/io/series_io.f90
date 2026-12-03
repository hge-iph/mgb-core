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
        & sample_value)
        character(*), intent(in) :: path
        real(real64), allocatable, intent(inout) :: sample_time(:)
        real(real64), allocatable, intent(inout) :: sample_value(:)
        character(4096) :: line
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
        count = 0
        do
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            if (.not. found) exit
            count = count + 1
        end do
        if (count < 2) error stop 'Time series needs at least two samples including closing coverage'
        rewind (input_unit)
        if (allocated(sample_time)) deallocate (sample_time)
        if (allocated(sample_value)) deallocate (sample_value)
        allocate (sample_time(count))
        allocate (sample_value(count))
        origin_day = calculate_integer_julian_day(origin_year, origin_month, origin_date)
        do index = 1, count
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            if (count_tokens(line) /= 5) error stop 'Series records require year month day hour value'
            if (scan(line, ',/*'//achar(34)//achar(39)) /= 0) error stop 'Invalid time series token'
            read (line, *, iostat=status) year, month, day, hour, value
            if (status /= 0) error stop 'Invalid time series record'
            if (month < 1 .or. month > 12 .or. day < 1 .or. day > 31 .or. hour < 0 .or. hour > 23) &
                & error stop 'Invalid series timestamp'
            if (.not. ieee_is_finite(value)) error stop 'Nonfinite time series value'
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
            sample_value(index) = value
            if (index > 1) then
                if (sample_time(index) <= sample_time(index - 1)) error stop 'Series timestamps must increase strictly'
            end if
        end do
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

    subroutine read_series_into_bank( &
        & path, &
        & bank_time, &
        & bank_value, &
        & offset, &
        & count, &
        & end_time)
        character(*), intent(in) :: path
        real(real64), allocatable, intent(inout) :: bank_time(:)
        real(real64), allocatable, intent(inout) :: bank_value(:)
        integer, intent(out) :: offset
        integer, intent(out) :: count
        real(real64), intent(in) :: end_time
        real(real64), allocatable :: sample_time(:)
        real(real64), allocatable :: sample_value(:)

        call read_time_series( &
            & path, &
            & sample_time, &
            & sample_value)
        call validate_series_coverage( &
            & sample_time, &
            & end_time)
        offset = size(bank_time) + 1
        count = size(sample_time)
        bank_time = [bank_time, sample_time]
        bank_value = [bank_value, sample_value]
    end subroutine read_series_into_bank

end module series_io
