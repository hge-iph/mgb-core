module assimilation_io
    use config, only: &
        & assimilation_enabled, &
        & boundary_discharge, &
        & boundary_stage, &
        & catchment_count, &
        & first_subbasin, &
        & input_directory, &
        & last_subbasin, &
        & model_timestep, &
        & series_instantaneous, &
        & timestep_count
    use attributes, only: catchment_subbasin
    use series_io, only: &
        & read_data_line, &
        & split_record, &
        & numeric_setting, &
        & valid_identifier, &
        & count_tokens, &
        & read_series_into_bank
    use forcing, only: &
        & allocate_assimilation_forcing, &
        & assimilation_series_id, &
        & assimilation_catchment, &
        & assimilation_condition, &
        & assimilation_series_index, &
        & assimilation_series_count, &
        & assimilation_series_offset, &
        & assimilation_series_time, &
        & assimilation_series_value, &
        & assimilation_index_by_catchment, &
        & assimilation_response_time
    use, intrinsic :: iso_fortran_env, only: real64
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    implicit none
    private
    public :: read_assimilation_data
contains
    subroutine read_assimilation_data
        character(4096) :: line
        character(4096) :: fields(4)
        integer :: input_unit
        integer :: status
        integer :: count
        integer :: index
        integer :: previous
        integer :: i_catch
        logical :: found
        real(real64) :: fraction
        if (assimilation_enabled /= 1) return
        open (newunit=input_unit, file=trim(input_directory)//'assimilation.txt', status='old', action='read', iostat=status)
        if (status /= 0) error stop 'Cannot open enabled assimilation input assimilation.txt'
        count = 0
        do
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            if (.not. found) exit
            count = count + 1
        end do
        rewind (input_unit)
        call allocate_assimilation_forcing( &
            & count)
        do index = 1, count
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            if (count_tokens(line) /= 4) &
                & error stop 'Assimilation requires series_id catchment_id condition f'
            call split_record( &
                & line, &
                & fields)
            if (.not. valid_identifier(trim(fields(1)))) error stop 'Invalid assimilation series identifier'
            read (fields(2), *, iostat=status) i_catch
            if (status /= 0) error stop 'Invalid assimilation catchment'
            if (verify(trim(fields(2)), '0123456789') /= 0) error stop 'Invalid assimilation catchment'
            if (i_catch < 1 .or. i_catch > catchment_count) error stop 'Assimilation catchment is outside the basin'
            if (catchment_subbasin(i_catch) < first_subbasin .or. catchment_subbasin(i_catch) > last_subbasin) &
                & error stop 'Assimilation catchment is outside the active subbasins'
            if (assimilation_index_by_catchment(i_catch) /= 0) error stop 'Multiple observations target the same catchment'
            assimilation_index_by_catchment(i_catch) = index
            assimilation_series_id(index) = fields(1)
            assimilation_catchment(index) = i_catch
            select case (trim(fields(3)))
            case ('discharge')
                assimilation_condition(index) = boundary_discharge
            case ('stage')
                assimilation_condition(index) = boundary_stage
            case default
                error stop 'Unknown assimilation condition; expected discharge or stage'
            end select
            fraction = numeric_setting(fields(4))
            if (fraction <= 0) error stop 'Assimilation f must be positive'
            assimilation_response_time(index) = fraction*real(model_timestep, real64)
            if (.not. ieee_is_finite(assimilation_response_time(index))) error stop 'Nonfinite assimilation response time'
            if (assimilation_response_time(index) <= 0) error stop 'Assimilation response time must be positive'
            ! A shared observation file has one bank entry and independent responses at its catchments.
            previous = 1
            do while (previous < index)
                if (assimilation_series_id(previous) == fields(1)) exit
                previous = previous + 1
            end do
            if (previous < index) then
                assimilation_series_index(index) = assimilation_series_index(previous)
            else
                assimilation_series_index(index) = index
                call read_series_into_bank( &
                    & trim(input_directory)//'assimilation_series/'//trim(fields(1))//'.txt', &
                    & assimilation_series_time, &
                    & assimilation_series_value, &
                    & assimilation_series_offset(index), &
                    & assimilation_series_count(index), &
                    & real(timestep_count, real64)*real(model_timestep, real64), &
                    & series_instantaneous)
            end if
        end do
        close (input_unit)
    end subroutine read_assimilation_data
end module assimilation_io
