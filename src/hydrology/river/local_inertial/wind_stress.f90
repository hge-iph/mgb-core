module river_inertial_wind_stress

    use, intrinsic :: iso_fortran_env, only: real32, real64
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use config, only: series_interval_mean
    use river_series, only: series_value
    implicit none
    private
    public :: compute_wind_source

contains

    pure subroutine compute_wind_source( &
        & azimuth, &
        & coefficient, &
        & direction_index, &
        & direction_offset, &
        & direction_count, &
        & direction_time, &
        & direction_value, &
        & wind_speed, &
        & time, &
        & source, &
        & speed_index, &
        & speed_offset, &
        & speed_count, &
        & speed_time, &
        & speed_value)
        real(real64), intent(in) :: azimuth(:)
        real(real64), intent(in) :: coefficient(:)
        integer, intent(in) :: direction_index(:)
        integer, intent(in) :: direction_offset(:)
        integer, intent(in) :: direction_count(:)
        real(real64), intent(in) :: direction_time(:)
        real(real64), intent(in) :: direction_value(:)
        real(real32), intent(in) :: wind_speed(:) ! Existing meteorological speed at 10 m [m/s].
        real(real64), intent(in) :: time          ! Outer-interval start relative to simulation start [s].
        real(real64), intent(out) :: source(:)    ! Momentum source per unit channel width [m2/s2].
        integer, intent(in), optional :: speed_index(:)
        integer, intent(in), optional :: speed_offset(:)
        integer, intent(in), optional :: speed_count(:)
        real(real64), intent(in), optional :: speed_time(:)
        real(real64), intent(in), optional :: speed_value(:)
        real(real64) :: speed
        real(real64), parameter :: radians_per_degree = acos(-1._real64)/180._real64
        real(real64) :: direction
        integer :: i_catch
        integer :: first_sample
        integer :: last_sample
        integer :: series_index

        if (present(speed_index)) then
            if (.not. present(speed_offset) .or. .not. present(speed_count) .or. &
                & .not. present(speed_time) .or. .not. present(speed_value)) &
                & error stop 'Independent hydraulic wind requires a complete speed bank'
        end if

        source = 0

        do i_catch = 1, size(source)
            ! Skip before loading direction so unlisted and zero-stress reaches are exact no-ops.
            if (coefficient(i_catch) == 0) cycle
            speed = real(wind_speed(i_catch), real64)
            if (present(speed_index)) then
                if (speed_index(i_catch) > 0) then
                    series_index = speed_index(i_catch)
                    first_sample = speed_offset(series_index)
                    last_sample = first_sample + speed_count(series_index) - 1
                    speed = series_value(speed_time(first_sample:last_sample), speed_value(first_sample:last_sample), &
                        & time, series_interval_mean)
                end if
            end if
            if (.not. ieee_is_finite(speed)) error stop 'Wind speed must be finite for active stress'
            if (speed < 0) error stop 'Wind speed must be nonnegative for active stress'
            series_index = direction_index(i_catch)
            first_sample = direction_offset(series_index)
            last_sample = first_sample + direction_count(series_index) - 1
            direction = series_value(direction_time(first_sample:last_sample), direction_value(first_sample:last_sample), &
                & time, series_interval_mean)
            ! A meteorological FROM bearing acts opposite the river's downstream bearing.
            source(i_catch) = -coefficient(i_catch)*speed**2*cos((direction - azimuth(i_catch))*radians_per_degree)
        end do
    end subroutine compute_wind_source

end module river_inertial_wind_stress
