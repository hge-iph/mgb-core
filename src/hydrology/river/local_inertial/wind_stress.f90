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
        & source)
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
        real(real64), parameter :: radians_per_degree = acos(-1._real64)/180._real64
        real(real64) :: direction
        integer :: i_catch
        integer :: first_sample
        integer :: last_sample
        integer :: series_index

        source = 0

        do i_catch = 1, size(source)
            ! Skip before loading direction so unlisted and zero-stress reaches are exact no-ops.
            if (coefficient(i_catch) == 0) cycle
            if (.not. ieee_is_finite(wind_speed(i_catch))) error stop 'Wind speed must be finite for active stress'
            if (wind_speed(i_catch) < 0) error stop 'Wind speed must be nonnegative for active stress'
            series_index = direction_index(i_catch)
            first_sample = direction_offset(series_index)
            last_sample = first_sample + direction_count(series_index) - 1
            direction = series_value(direction_time(first_sample:last_sample), direction_value(first_sample:last_sample), &
                & time, series_interval_mean)
            ! A meteorological FROM bearing acts opposite the river's downstream bearing.
            source(i_catch) = -coefficient(i_catch)*real(wind_speed(i_catch), real64)**2 &
                & *cos((direction - azimuth(i_catch))*radians_per_degree)
        end do
    end subroutine compute_wind_source

end module river_inertial_wind_stress
