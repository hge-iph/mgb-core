module river_series

    use, intrinsic :: iso_fortran_env, only: &
        & int32, &
        & real64
    use config, only: &
        & series_interpolated, &
        & series_interval_mean
    implicit none
    private
    public :: instantaneous_sample
    public :: series_value
    public :: series_integral

contains

    pure integer function instantaneous_sample( &
        & sample_time, &
        & time, &
        & timestep) result(sample)
        real(real64), intent(in) :: sample_time(:)
        real(real64), intent(in) :: time
        real(real64), intent(in) :: timestep
        integer :: first
        integer :: last
        integer :: middle
        real(real64) :: outer_start
        first = 1
        last = size(sample_time)
        outer_start = floor((time + 1.e-7_real64)/timestep)*timestep
        sample = 0
        do while (first <= last)
            middle = first + (last - first)/2
            if (abs(sample_time(middle) - outer_start) < 1.e-6_real64) then
                sample = middle
                return
            elseif (sample_time(middle) < outer_start) then
                first = middle + 1
            else
                last = middle - 1
            end if
        end do
    end function instantaneous_sample

    pure integer function find_interval( &
        & sample_time, &
        & sample_value, &
        & time) result(index)
        real(real64), intent(in) :: sample_time(:)
        real(real64), intent(in) :: sample_value(:)
        real(real64), intent(in) :: time
        integer :: left
        integer :: right
        integer :: middle

        if (size(sample_time) < 2) error stop 'Time series needs a closing sample'
        if (time < sample_time(1) .or. time > sample_time(size(sample_time))) error stop 'Time outside series coverage'
        left = 1
        right = size(sample_time)
        do while (right - left > 1)
            middle = (left + right)/2
            if (sample_time(middle) <= time) then
                left = middle
            else
                right = middle
            end if
        end do
        index = left
    end function find_interval

    pure function series_value( &
        & sample_time, &
        & sample_value, &
        & time, &
        & mode) result(value)
        real(real64), intent(in) :: sample_time(:)
        real(real64), intent(in) :: sample_value(:)
        real(real64), intent(in) :: time
        integer(int32), intent(in) :: mode
        real(real64) :: value
        integer :: index
        real(real64) :: fraction

        index = find_interval(sample_time, sample_value, time)
        select case (mode)
        case (series_interval_mean)
            value = sample_value(index)
        case (series_interpolated)
            fraction = (time - sample_time(index))/(sample_time(index + 1) - sample_time(index))
            value = sample_value(index) + fraction*(sample_value(index + 1) - sample_value(index))
        case default
            error stop 'Unsupported time series interpretation'
        end select
    end function series_value

    pure function series_integral( &
        & sample_time, &
        & sample_value, &
        & start_time, &
        & end_time, &
        & mode) result(volume)
        real(real64), intent(in) :: sample_time(:)
        real(real64), intent(in) :: sample_value(:)
        real(real64), intent(in) :: start_time
        real(real64), intent(in) :: end_time
        integer(int32), intent(in) :: mode
        real(real64) :: volume
        real(real64) :: cursor
        real(real64) :: finish
        real(real64) :: first_value
        real(real64) :: last_value
        integer :: index

        if (end_time < start_time) error stop 'Reversed series integration interval'
        index = find_interval(sample_time, sample_value, start_time)
        if (end_time > sample_time(size(sample_time))) error stop 'Time outside series coverage'
        volume = 0
        cursor = start_time
        do while (cursor < end_time)
            finish = min(end_time, sample_time(index + 1))
            select case (mode)
            case (series_interval_mean)
                volume = volume + (finish - cursor)*sample_value(index)
            case (series_interpolated)
                first_value = series_value(sample_time, sample_value, cursor, mode)
                last_value = series_value(sample_time, sample_value, finish, mode)
                volume = volume + 0.5_real64*(finish - cursor)*(first_value + last_value)
            case default
                error stop 'Unsupported time series interpretation'
            end select
            cursor = finish
            index = index + 1
        end do
    end function series_integral

end module river_series
