module river_wind_stress

    use, intrinsic :: iso_fortran_env, only: real32, real64
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use river_extension_types, only: &
        & wind_data, &
        & series_interval_mean
    use river_series, only: &
        & series_value
    implicit none
    private
    public :: compute_wind_source

contains

    pure subroutine compute_wind_source( &
        & data, &
        & wind_speed, &
        & time, &
        & source)
        type(wind_data), intent(in) :: data
        real(real32), intent(in) :: wind_speed(:) ! Existing meteorological speed at 10 m [m/s].
        real(real64), intent(in) :: time          ! Outer-interval start relative to simulation start [s].
        real(real64), intent(out) :: source(:)    ! Momentum source per unit channel width [m2/s2].
        real(real64), parameter :: radians_per_degree = acos(-1._real64)/180._real64
        real(real64) :: direction
        integer :: i_catch
        integer :: series_index

        source = 0
        if (.not. data%enabled) return
        associate ( &
            & azimuth => data%azimuth, &
            & coefficient => data%stress_coefficient, &
            & direction_index => data%direction_series_index, &
            & directions => data%direction_series)

            do i_catch = 1, size(source)
                ! Skip before loading direction so unlisted and zero-stress reaches are exact no-ops.
                if (coefficient(i_catch) == 0) cycle
                if (.not. ieee_is_finite(wind_speed(i_catch))) error stop 'Wind speed must be finite for active stress'
                if (wind_speed(i_catch) < 0) error stop 'Wind speed must be nonnegative for active stress'
                series_index = direction_index(i_catch)
                direction = series_value(directions(series_index), time, series_interval_mean)
                ! A meteorological FROM bearing acts opposite the river's downstream bearing.
                source(i_catch) = -coefficient(i_catch)*real(wind_speed(i_catch), real64)**2 &
                    & *cos((direction - azimuth(i_catch))*radians_per_degree)
            end do
        end associate
    end subroutine compute_wind_source

end module river_wind_stress
