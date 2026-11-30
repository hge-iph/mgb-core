module wind_io

    use, intrinsic :: iso_fortran_env, only: real64
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use configuration_types, only: &
        & io_settings, &
        & run_settings, &
        & simulation_clock
    use geometry_types, only: &
        & catchment_geometry
    use river_extension_types, only: &
        & wind_data
    use series_io, only: &
        & read_data_line, &
        & count_tokens, &
        & read_time_series, &
        & validate_series_coverage
    implicit none
    private
    public :: read_wind_data

contains

    subroutine read_wind_data( &
        & io, &
        & settings, &
        & clock, &
        & basin, &
        & data)
        type(io_settings), intent(in) :: io
        type(run_settings), intent(in) :: settings
        type(simulation_clock), intent(in) :: clock
        type(catchment_geometry), intent(in) :: basin
        type(wind_data), intent(out) :: data
        character(4096) :: line
        character(4096) :: series_id
        character(64), allocatable :: series_ids(:)
        integer :: input_unit
        integer :: status
        integer :: record_count
        integer :: series_count
        integer :: series_index
        integer :: i_record
        integer :: i_catch
        logical :: found
        logical, allocatable :: listed(:)
        real(real64) :: azimuth
        real(real64) :: coefficient
        real(real64) :: end_time

        open (newunit=input_unit, file=trim(io%input_directory)//'wind_parameters.txt', &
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
        allocate (data%azimuth(basin%catchment_count))
        allocate (data%stress_coefficient(basin%catchment_count))
        allocate (data%direction_series_index(basin%catchment_count))
        allocate (listed(basin%catchment_count))
        allocate (series_ids(record_count))
        data%azimuth = 0
        data%stress_coefficient = 0
        data%direction_series_index = 0
        listed = .false.
        series_count = 0
        do i_record = 1, record_count
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            if (trim(line) == 'catchment river_azimuth_deg stress_coefficient direction_series' .and. i_record == 1) cycle
            if (count_tokens(line) /= 4) error stop 'Wind records require catchment azimuth coefficient direction_series'
            ! List-directed repetition, separators and null fields are outside this text contract.
            if (scan(line, ',/*'//achar(34)//achar(39)) /= 0) error stop 'Invalid wind parameter token'
            read (line, *, iostat=status) i_catch, azimuth, coefficient, series_id
            if (status /= 0) error stop 'Invalid wind parameter record'
            if (i_catch < 1 .or. i_catch > basin%catchment_count) error stop 'Wind catchment outside basin'
            if (listed(i_catch)) error stop 'Duplicate wind catchment'
            if (.not. ieee_is_finite(azimuth) .or. .not. ieee_is_finite(coefficient)) &
                & error stop 'Nonfinite wind parameter'
            if (azimuth < 0 .or. azimuth > 360) error stop 'Wind azimuth must be between 0 and 360 degrees'
            if (coefficient < 0) error stop 'Wind stress coefficient must be nonnegative'
            if (len_trim(series_id) > 64 .or. len_trim(series_id) == 0) error stop 'Invalid wind direction series ID'
            if (verify(trim(series_id), 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-') /= 0) &
                & error stop 'Invalid wind direction series ID'
            listed(i_catch) = .true.
            data%azimuth(i_catch) = modulo(azimuth, 360._real64)
            data%stress_coefficient(i_catch) = coefficient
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
            data%direction_series_index(i_catch) = series_index
        end do
        close (input_unit)
        allocate (data%direction_series(series_count))
        end_time = real(settings%timestep_count, real64)*real(settings%model_timestep, real64)
        do series_index = 1, series_count
            data%direction_series(series_index)%id = series_ids(series_index)
            call read_time_series( &
                & trim(io%input_directory)//'wind_direction/'//trim(series_ids(series_index))//'.txt', &
                & clock, &
                & data%direction_series(series_index))
            call validate_series_coverage( &
                & data%direction_series(series_index), &
                & end_time)
            if (any(data%direction_series(series_index)%value < 0) &
                & .or. any(data%direction_series(series_index)%value > 360)) &
                & error stop 'Wind direction must be between 0 and 360 degrees'
            data%direction_series(series_index)%value = modulo(data%direction_series(series_index)%value, 360._real64)
        end do
        data%enabled = .true.
    end subroutine read_wind_data

end module wind_io
