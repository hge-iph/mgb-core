module withdrawal_io

    use, intrinsic :: iso_fortran_env, only: int32, real64
    implicit none
    private
    public :: read_water_extraction_data, update_water_extraction_for_year

    real(real64), allocatable :: withdrawal_flow_by_catchment_year(:, :)
    real(real64), allocatable :: consumption_flow_by_catchment_year(:, :)
    integer(int32) :: first_withdrawal_year
    integer(int32) :: first_consumption_year
    integer(int32) :: last_reported_withdrawal_year = -999999

contains

    subroutine read_water_extraction_data
        use config, only: &
            & water_return_enable, &
            & water_use_consumption_file, &
            & water_use_withdrawal_file, &
            & write_water_use

        implicit none

        call read_annual_flow_file( &
            & trim(water_use_withdrawal_file), &
            & withdrawal_flow_by_catchment_year, &
            & first_withdrawal_year)
        if (water_return_enable == 1 .or. write_water_use == 1) then
            call read_annual_flow_file( &
                & trim(water_use_consumption_file), &
                & consumption_flow_by_catchment_year, &
                & first_consumption_year)
        end if
    end subroutine read_water_extraction_data

    subroutine read_annual_flow_file( &
        & filename, &
        & flow_by_catchment_year, &
        & first_data_year)
        use attributes, only: catchment_code
        use config, only: input_directory, io_unit_log

        implicit none

        character(len=*), intent(in) :: filename
        real(real64), allocatable, intent(out) :: flow_by_catchment_year(:, :)
        integer(int32), intent(out) :: first_data_year

        integer(int32), parameter :: extraction_input_unit = 57
        integer(int32) :: record_count
        integer(int32) :: record_index
        integer(int32) :: i_catch
        integer(int32) :: input_code
        integer(int32) :: input_year
        integer(int32) :: matched_record_count
        integer(int32) :: iostat_value
        integer(int32), allocatable :: catchment_index_by_code(:)
        integer(int32), allocatable :: record_catchment_index(:)
        integer(int32), allocatable :: record_year(:)
        real(real64), allocatable :: record_flow(:)
        real(real64) :: input_code_value
        real(real64) :: input_year_value
        real(real64) :: input_flow
        character(len=512) :: line
        character(len=256) :: input_filename
        character(len=256) :: fallback_filename

        input_filename = input_directory//trim(filename)
        open (extraction_input_unit, file=trim(input_filename), status='old', action='read', &
            & iostat=iostat_value)
        if (iostat_value /= 0) then
            fallback_filename = input_filename(:len_trim(input_filename) - 4)
            open (extraction_input_unit, file=trim(fallback_filename), status='old', action='read', &
                & iostat=iostat_value)
            input_filename = fallback_filename
        end if
        if (iostat_value /= 0) then
            write (io_unit_log, '(A,A)') 'Could not open input file ', trim(input_filename)
            error stop 'Could not open annual withdrawal or consumption input file'
        end if
        write (io_unit_log, '(A,A)') 'Reading annual flow from ', trim(input_filename)

        read (extraction_input_unit, '(A)', iostat=iostat_value) line
        if (iostat_value /= 0) then
            close (extraction_input_unit)
            return
        end if

        record_count = 0
        do
            read (extraction_input_unit, '(A)', iostat=iostat_value) line
            if (iostat_value < 0) exit
            if (iostat_value > 0) error stop 'Could not read annual catchment flow input'
            if (len_trim(line) == 0) cycle
            record_count = record_count + 1
        end do

        write (io_unit_log, '(A,A,I0)') trim(filename), ' data rows: ', record_count
        if (record_count == 0) return

        allocate (record_catchment_index(record_count))
        allocate (record_year(record_count))
        allocate (record_flow(record_count))
        allocate (catchment_index_by_code(maxval(catchment_code)))
        catchment_index_by_code = 0
        do i_catch = 1, size(catchment_code)
            catchment_index_by_code(catchment_code(i_catch)) = i_catch
        end do

        rewind (extraction_input_unit)
        read (extraction_input_unit, '(A)') line

        record_index = 0
        matched_record_count = 0
        do while (record_index < record_count)
            read (extraction_input_unit, '(A)') line
            if (len_trim(line) == 0) cycle
            record_index = record_index + 1
            read (line, *, iostat=iostat_value) input_code_value, input_flow, input_year_value
            if (iostat_value /= 0) error stop 'Invalid row in annual catchment flow input'
            if (abs(input_code_value - anint(input_code_value)) > 0.0001_real64) then
                error stop 'Catchment code in annual flow input must be an integer'
            end if
            if (abs(input_year_value - anint(input_year_value)) > 0.0001_real64) then
                error stop 'Year in annual flow input must be an integer'
            end if
            if (input_flow < 0.0_real64) error stop 'Annual catchment flow must be nonnegative'

            input_code = nint(input_code_value, kind=int32)
            input_year = nint(input_year_value, kind=int32)
            record_catchment_index(record_index) = 0
            if (input_code > 0 .and. input_code <= size(catchment_index_by_code)) then
                record_catchment_index(record_index) = catchment_index_by_code(input_code)
            end if
            if (record_catchment_index(record_index) > 0) matched_record_count = matched_record_count + 1
            record_year(record_index) = input_year
            record_flow(record_index) = input_flow
        end do

        close (extraction_input_unit)

        first_data_year = minval(record_year)
        allocate (flow_by_catchment_year( &
            & size(catchment_code), &
            & maxval(record_year) - first_data_year + 1))
        flow_by_catchment_year = 0.0_real64
        do record_index = 1, record_count
            i_catch = record_catchment_index(record_index)
            if (i_catch == 0) cycle
            input_year = record_year(record_index) - first_data_year + 1
            flow_by_catchment_year(i_catch, input_year) = record_flow(record_index)
        end do

        write (io_unit_log, '(A,A,I0,A,I0,A)') trim(filename), ' rows: ', record_count, &
            & '; matching catchment rows: ', matched_record_count, '.'
    end subroutine read_annual_flow_file

    subroutine update_water_extraction_for_year(current_year)
        use config, only: io_unit_log, model_timestep
        use forcing, only: &
            & water_consumption_rate, &
            & water_consumption_volume, &
            & water_extraction_rate, &
            & water_extraction_volume

        implicit none

        integer(int32), intent(in) :: current_year
        integer(int32) :: year_index
        real(real64) :: requested_withdrawal_volume
        real(real64) :: requested_consumption_volume

        water_extraction_volume = 0.0_real64
        water_consumption_volume = 0.0_real64
        water_extraction_rate = 0.0_real64
        water_consumption_rate = 0.0_real64
        if (allocated(withdrawal_flow_by_catchment_year)) then
            year_index = current_year - first_withdrawal_year + 1
            if (year_index >= 1 .and. year_index <= size(withdrawal_flow_by_catchment_year, 2)) then
                water_extraction_rate = withdrawal_flow_by_catchment_year(:, year_index)
                water_extraction_volume = water_extraction_rate*real(model_timestep, real64)
            end if
        end if
        if (allocated(consumption_flow_by_catchment_year)) then
            year_index = current_year - first_consumption_year + 1
            if (year_index >= 1 .and. year_index <= size(consumption_flow_by_catchment_year, 2)) then
                water_consumption_rate = consumption_flow_by_catchment_year(:, year_index)
                water_consumption_volume = water_consumption_rate*real(model_timestep, real64)
            end if
        end if

        if (current_year /= last_reported_withdrawal_year) then
            requested_withdrawal_volume = sum(water_extraction_volume)
            requested_consumption_volume = sum(water_consumption_volume)
            write (io_unit_log, '(A,I0,A,ES14.6,A,ES14.6,A,I0,A,I0)') 'Water-use year ', current_year, &
                & ': withdrawal volume per timestep (m3) = ', requested_withdrawal_volume, &
                & '; consumption volume (m3) = ', requested_consumption_volume, &
                & '; withdrawal catchments = ', count(water_extraction_volume > 0.0_real64), &
                & '; consumption catchments = ', count(water_consumption_volume > 0.0_real64)
            last_reported_withdrawal_year = current_year
        end if
    end subroutine update_water_extraction_for_year

end module withdrawal_io
