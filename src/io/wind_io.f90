module wind_io
    use config, only: &
        & catchment_count, &
        & input_directory, &
        & model_timestep, &
        & timestep_count
    use forcing, only: &
        & wind_series_count, &
        & wind_series_offset, &
        & wind_series_time, &
        & wind_series_value, &
        & wind_speed_series_count, &
        & wind_speed_series_offset, &
        & wind_speed_series_time, &
        & wind_speed_series_value
    use parameters, only: &
        & wind_azimuth, &
        & wind_direction_series_index, &
        & wind_speed_series_index, &
        & wind_stress_coefficient

    use, intrinsic :: iso_fortran_env, only: real64
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use series_io, only: &
        & read_data_line, &
        & count_tokens, &
        & read_series_into_bank
    implicit none
    private
    public :: read_wind_data

contains
    subroutine read_wind_data
        character(4096) :: line
        character(4096) :: series_id
        character(4096) :: speed_id
        character(64), allocatable :: series_ids(:)
        character(64), allocatable :: speed_ids(:)
        integer :: input_unit
        integer :: status
        integer :: record_count
        integer :: series_count
        integer :: speed_count
        integer :: speed_index
        integer :: field_count
        integer :: first_sample
        integer :: last_sample
        integer :: series_index
        integer :: i_record
        integer :: i_catch
        logical :: found
        logical, allocatable :: listed(:)
        real(real64) :: azimuth
        real(real64) :: coefficient
        real(real64) :: end_time

        open (newunit=input_unit, file=trim(input_directory)//'wind_parameters.txt', &
            & status='old', action='read', iostat=status)
        if (status /= 0) error stop 'Cannot open wind_parameters.txt'
        record_count = 0
        do
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            if (.not. found) exit
            record_count = record_count + 1
        end do
        rewind (input_unit)
        allocate (wind_azimuth(catchment_count))
        allocate (wind_stress_coefficient(catchment_count))
        allocate (wind_direction_series_index(catchment_count))
        allocate (wind_speed_series_index(catchment_count))
        allocate (listed(catchment_count))
        allocate (series_ids(record_count))
        allocate (speed_ids(record_count))
        wind_azimuth = 0
        wind_stress_coefficient = 0
        wind_direction_series_index = 0
        wind_speed_series_index = 0
        speed_count = 0
        listed = .false.
        series_count = 0
        do i_record = 1, record_count
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            if (index(trim(line), 'catchment river_azimuth_deg stress_coefficient direction_series') == 1 &
                & .and. i_record == 1) cycle
            field_count = count_tokens(line)
            if (field_count /= 4 .and. field_count /= 5) &
                & error stop 'Wind records require catchment azimuth coefficient direction_series [speed_series]'
            ! List-directed repetition, separators and null fields are outside this text contract.
            if (scan(line, ',/*'//achar(34)//achar(39)) /= 0) error stop 'Invalid wind parameter token'
            read (line, *, iostat=status) i_catch, azimuth, coefficient, series_id
            if (status /= 0) error stop 'Invalid wind parameter record'
            if (i_catch < 1 .or. i_catch > catchment_count) error stop 'Wind catchment outside basin'
            if (listed(i_catch)) error stop 'Duplicate wind catchment'
            if (.not. ieee_is_finite(azimuth) .or. .not. ieee_is_finite(coefficient)) &
                & error stop 'Nonfinite wind parameter'
            if (azimuth < 0 .or. azimuth > 360) error stop 'Wind azimuth must be between 0 and 360 degrees'
            if (coefficient < 0) error stop 'Wind stress coefficient must be nonnegative'
            if (len_trim(series_id) > 64 .or. len_trim(series_id) == 0) error stop 'Invalid wind direction series ID'
            if (verify(trim(series_id), 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-') /= 0) &
                & error stop 'Invalid wind direction series ID'
            speed_id = ''
            if (field_count == 5) then
                read (line, *, iostat=status) i_catch, azimuth, coefficient, series_id, speed_id
                if (status /= 0) error stop 'Invalid hydraulic wind speed series'
                if (len_trim(speed_id) > 64 .or. len_trim(speed_id) == 0) error stop 'Invalid wind speed series ID'
                if (verify(trim(speed_id), 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-') /= 0) &
                    & error stop 'Invalid wind speed series ID'
            end if
            listed(i_catch) = .true.
            wind_azimuth(i_catch) = modulo(azimuth, 360._real64)
            wind_stress_coefficient(i_catch) = coefficient
            ! A listed zero coefficient is physically disabled and needs no direction data.
            if (coefficient == 0) cycle
            series_index = 1
            do while (series_index <= series_count)
                if (series_ids(series_index) == series_id) exit
                series_index = series_index + 1
            end do
            if (series_index > series_count) then
                series_count = series_count + 1
                series_ids(series_count) = series_id
            end if
            wind_direction_series_index(i_catch) = series_index
            if (field_count == 5) then
                speed_index = 1
                do while (speed_index <= speed_count)
                    if (speed_ids(speed_index) == speed_id) exit
                    speed_index = speed_index + 1
                end do
                if (speed_index > speed_count) then
                    speed_count = speed_count + 1
                    speed_ids(speed_count) = speed_id
                end if
                wind_speed_series_index(i_catch) = speed_index
            end if
        end do
        close (input_unit)
        allocate (wind_series_offset(series_count))
        allocate (wind_series_count(series_count))
        allocate (wind_series_time(0))
        allocate (wind_series_value(0))
        allocate (wind_speed_series_offset(speed_count))
        allocate (wind_speed_series_count(speed_count))
        allocate (wind_speed_series_time(0))
        allocate (wind_speed_series_value(0))
        end_time = real(timestep_count, real64)*real(model_timestep, real64)
        do speed_index = 1, speed_count
            call read_series_into_bank( &
                & trim(input_directory)//'wind_speed_series/'//trim(speed_ids(speed_index))//'.txt', &
                & wind_speed_series_time, &
                & wind_speed_series_value, &
                & wind_speed_series_offset(speed_index), &
                & wind_speed_series_count(speed_index), &
                & end_time)
            first_sample = wind_speed_series_offset(speed_index)
            last_sample = first_sample + wind_speed_series_count(speed_index) - 1
            if (any(wind_speed_series_value(first_sample:last_sample) < 0)) error stop 'Wind speed must be nonnegative'
        end do
        do series_index = 1, series_count
            call read_series_into_bank( &
                & trim(input_directory)//'wind_direction/'//trim(series_ids(series_index))//'.txt', &
                & wind_series_time, &
                & wind_series_value, &
                & wind_series_offset(series_index), &
                & wind_series_count(series_index), &
                & end_time)
            first_sample = wind_series_offset(series_index)
            last_sample = first_sample + wind_series_count(series_index) - 1
            if (any(wind_series_value(first_sample:last_sample) < 0) &
                & .or. any(wind_series_value(first_sample:last_sample) > 360)) &
                & error stop 'Wind direction must be between 0 and 360 degrees'
            wind_series_value(first_sample:last_sample) = modulo(wind_series_value(first_sample:last_sample), 360._real64)
        end do
    end subroutine read_wind_data

end module wind_io
