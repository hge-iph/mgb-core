program wind_contracts
    use, intrinsic :: iso_fortran_env, only: real32, real64
    use, intrinsic :: ieee_arithmetic, only: ieee_value, ieee_quiet_nan, ieee_positive_inf
    use river_extension_types, only: &
        & wind_data
    use river_wind_stress, only: &
        & compute_wind_source
    use wind_io, only: &
        & read_wind_data
    use configuration_types, only: &
        & io_settings, &
        & run_settings, &
        & simulation_clock
    use geometry_types, only: &
        & catchment_geometry
    implicit none
    type(wind_data) :: data
    type(io_settings) :: io
    type(run_settings) :: settings
    type(simulation_clock) :: clock
    type(catchment_geometry) :: basin
    real(real32) :: speed(4)
    real(real64) :: source(4)
    character(16) :: mode

    call get_command_argument(1, mode)
    speed = 10._real32
    if (trim(mode) == 'io' .or. trim(mode) == 'validate' .or. trim(mode) == 'zero_io') then
        io%input_directory = 'input/'
        settings%model_timestep = 3600
        settings%timestep_count = 2
        clock%year = 2020
        clock%month = 1
        clock%day = 1
        basin%catchment_count = 4
        call read_wind_data( &
            & io, &
            & settings, &
            & clock, &
            & basin, &
            & data)
        if (trim(mode) == 'validate') stop
        if (trim(mode) == 'zero_io') then
            if (size(data%direction_series) /= 0) error stop 'Zero coefficients loaded direction series'
            if (any(data%direction_series_index /= 0)) error stop 'Zero coefficients have direction mapping'
            speed = ieee_value(0._real32, ieee_quiet_nan)
            call compute_wind_source( &
                & data, &
                & speed, &
                & -999._real64, &
                & source)
            if (any(source /= 0)) error stop 'Zero coefficient produced stress'
            stop
        end if
        if (size(data%direction_series) /= 1) error stop 'Direction series must be shared'
        if (any(data%direction_series_index /= [1, 0, 1, 0])) error stop 'Sparse direction mapping'
        if (any(data%stress_coefficient /= [2.e-5_real64, 0._real64, 4.e-5_real64, 0._real64])) &
            & error stop 'Actual dimensionless stress coefficients'
        if (data%azimuth(1) /= 0) error stop 'Full-turn azimuth normalization'
        call compute_wind_source( &
            & data, &
            & speed, &
            & 1800._real64, &
            & source)
        if (abs(source(1) + 0.002_real64) > 1.e-15_real64) error stop 'Held direction and input speed'
        if (abs(source(3) - 0.004_real64) > 1.e-15_real64) error stop 'Shared direction projection'
        if (source(2) /= 0 .or. source(4) /= 0) error stop 'Unlisted catchment stress'
        stop
    end if

    call compute_wind_source( &
        & data, &
        & speed, &
        & 0._real64, &
        & source)
    if (any(source /= 0)) error stop 'Disabled wind must need no allocated inputs'
    data%enabled = .true.
    allocate (data%azimuth(4))
    allocate (data%stress_coefficient(4))
    allocate (data%direction_series_index(4))
    allocate (data%direction_series(1))
    allocate (data%direction_series(1)%time(3))
    allocate (data%direction_series(1)%value(3))
    data%azimuth = [0._real64, 180._real64, 90._real64, 0._real64]
    data%stress_coefficient = [2.e-5_real64, 2.e-5_real64, 2.e-5_real64, 0._real64]
    data%direction_series_index = [1, 1, 1, 0]
    data%direction_series(1)%time = [0._real64, 3600._real64, 7200._real64]
    data%direction_series(1)%value = [0._real64, 180._real64, 90._real64]
    select case (trim(mode))
    case ('negative')
        speed(1) = -9999._real32
    case ('nan')
        speed(1) = ieee_value(0._real32, ieee_quiet_nan)
    case ('infinite')
        speed(1) = ieee_value(0._real32, ieee_positive_inf)
    end select
    if (trim(mode) == 'negative' .or. trim(mode) == 'nan' .or. trim(mode) == 'infinite') then
        call compute_wind_source( &
            & data, &
            & speed, &
            & 1800._real64, &
            & source)
        stop
    end if
    speed(4) = ieee_value(0._real32, ieee_quiet_nan)
    call compute_wind_source( &
        & data, &
        & speed, &
        & 1800._real64, &
        & source)
    if (abs(source(1) + 0.002_real64) > 1.e-15_real64) error stop 'Upstream wind sign or direction interpolation'
    if (abs(source(2) - 0.002_real64) > 1.e-15_real64) error stop 'Downstream wind sign'
    if (abs(source(3)) > 1.e-15_real64) error stop 'Cross-channel projection'
    if (source(4) /= 0) error stop 'Zero coefficient accessed missing mapping'
    call compute_wind_source( &
        & data, &
        & speed, &
        & 3600._real64, &
        & source)
    if (abs(source(1) - 0.002_real64) > 1.e-15_real64) error stop 'New interval direction'
    speed = 20._real32
    call compute_wind_source( &
        & data, &
        & speed, &
        & 3600._real64, &
        & source)
    if (abs(source(1) - 0.008_real64) > 1.e-15_real64) error stop 'Wind stress quadratic speed scaling'
    data%stress_coefficient = 0
    speed = ieee_value(0._real32, ieee_quiet_nan)
    deallocate (data%direction_series)
    call compute_wind_source( &
        & data, &
        & speed, &
        & -999._real64, &
        & source)
    if (any(source /= 0)) error stop 'Zero coefficients must need no direction series'
end program wind_contracts
