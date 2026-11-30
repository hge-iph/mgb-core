module river_series

    use, intrinsic :: iso_fortran_env, only: &
        & int32, &
        & real64
    use river_extension_types, only: &
        & time_series, &
        & series_instantaneous, &
        & series_interval_mean
    implicit none
    private
    public :: series_value
    public :: series_integral

contains

    pure integer function find_interval( &
        & data, &
        & time) result(index)
        type(time_series), intent(in) :: data
        real(real64), intent(in) :: time
        integer :: left
        integer :: right
        integer :: middle

        if (.not. allocated(data%time)) error stop 'Time series is not loaded'
        if (size(data%time) < 2) error stop 'Time series needs a closing sample'
        if (time < data%time(1) .or. time > data%time(size(data%time))) error stop 'Time outside series coverage'
        left = 1
        right = size(data%time)
        do while (right - left > 1)
            middle = (left + right)/2
            if (data%time(middle) <= time) then
                left = middle
            else
                right = middle
            end if
        end do
        index = left
    end function find_interval

    pure function series_value( &
        & data, &
        & time, &
        & mode) result(value)
        type(time_series), intent(in) :: data
        real(real64), intent(in) :: time
        integer(int32), intent(in) :: mode
        real(real64) :: value
        integer :: index
        real(real64) :: fraction

        index = find_interval(data, time)
        select case (mode)
        case (series_interval_mean)
            value = data%value(index)
        case (series_instantaneous)
            fraction = (time - data%time(index))/(data%time(index + 1) - data%time(index))
            value = data%value(index) + fraction*(data%value(index + 1) - data%value(index))
        case default
            error stop 'Unsupported time series interpretation'
        end select
    end function series_value

    pure function series_integral( &
        & data, &
        & start_time, &
        & end_time, &
        & mode) result(volume)
        type(time_series), intent(in) :: data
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
        index = find_interval(data, start_time)
        if (end_time > data%time(size(data%time))) error stop 'Time outside series coverage'
        volume = 0
        cursor = start_time
        do while (cursor < end_time)
            finish = min(end_time, data%time(index + 1))
            select case (mode)
            case (series_interval_mean)
                volume = volume + (finish - cursor)*data%value(index)
            case (series_instantaneous)
                first_value = series_value(data, cursor, mode)
                last_value = series_value(data, finish, mode)
                volume = volume + 0.5_real64*(finish - cursor)*(first_value + last_value)
            case default
                error stop 'Unsupported time series interpretation'
            end select
            cursor = finish
            index = index + 1
        end do
    end function series_integral

end module river_series
