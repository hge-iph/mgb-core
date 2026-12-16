module boundary_io
    use config, only: &
        & boundary_discharge, &
        & boundary_stage, &
        & boundary_linear_rating, &
        & catchment_count, &
        & first_subbasin, &
        & input_directory, &
        & last_subbasin, &
        & model_timestep, &
        & series_instantaneous, &
        & series_interpolated, &
        & timestep_count
    use attributes, only: catchment_subbasin
    use series_io, only: &
        & read_data_line, &
        & split_record, &
        & numeric_setting, &
        & valid_identifier, &
        & count_tokens, &
        & read_series_into_bank
    use, intrinsic :: iso_fortran_env, only: real64
    use forcing, only: &
        & allocate_boundary_forcing, &
        & boundary_id, &
        & boundary_catchment, &
        & boundary_condition, &
        & boundary_mode, &
        & boundary_series_index, &
        & boundary_series_count, &
        & boundary_series_offset, &
        & boundary_series_time, &
        & boundary_series_value
    use config, only: &
        & boundaries_enabled, &
        & routing_method, &
        & downstream_water_surface_slope
    use parameters, only: routing_downstream_catchment
    use forcing, only: &
        & outlet_index, &
        & outlet_slope, &
        & outlet_offset, &
        & outlet_rating_coefficient, &
        & outlet_rating_threshold
    implicit none
    private
    public :: read_boundary_data
contains
    subroutine read_boundary_data
        character(4096) :: line
        character(4096) :: fields(8)
        integer :: input_unit
        integer :: status
        integer :: count
        integer :: index
        integer :: previous
        integer :: i_catch
        integer :: field_count
        logical :: found
        real(real64) :: end_time
        if (boundaries_enabled /= 1) return
        open (newunit=input_unit, file=trim(input_directory)//'boundaries.txt', status='old', action='read', iostat=status)
        if (status /= 0) error stop 'Cannot open enabled boundary input boundaries.txt'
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
        call allocate_boundary_forcing( &
            & count)
        end_time = real(timestep_count, real64)*real(model_timestep, real64)
        do index = 1, count
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            field_count = count_tokens(line)
            if (field_count /= 5 .and. field_count /= 6 .and. field_count /= 8) &
                & error stop 'Boundary records require downstream role and a supported condition'
            call split_record( &
                & line, &
                & fields)
            if (.not. valid_identifier(trim(fields(1)))) error stop 'Invalid river identifier'
            read (fields(2), *, iostat=status) i_catch
            if (status /= 0) error stop 'Invalid river catchment'
            if (verify(trim(fields(2)), '0123456789') /= 0) error stop 'Invalid river catchment'
            if (i_catch < 1 .or. i_catch > catchment_count) error stop 'River catchment is outside the basin'
            if (catchment_subbasin(i_catch) < first_subbasin .or. catchment_subbasin(i_catch) > last_subbasin) &
                & error stop 'River catchment is outside the active subbasins'
            if (fields(3) /= 'downstream') &
                & error stop 'Boundary role must be downstream'
            if (routing_downstream_catchment(i_catch) >= 0 .or. routing_method(i_catch) /= 1) &
                & error stop 'Downstream condition requires an active inertial outlet'
            if (outlet_index(i_catch) /= 0) error stop 'Duplicate downstream condition'
            outlet_index(i_catch) = index
            boundary_catchment(index) = i_catch
            boundary_id(index) = fields(1)
            do previous = 1, index - 1
                if (boundary_id(previous) == fields(1)) error stop 'Duplicate boundary identifier'
            end do
            if (fields(4) == 'linear_rating') then
                if (field_count /= 6) error stop 'Linear rating requires coefficient and threshold elevation'
                boundary_condition(index) = boundary_linear_rating
                outlet_rating_coefficient(index) = numeric_setting(fields(5))
                outlet_rating_threshold(index) = numeric_setting(fields(6))
                if (outlet_rating_coefficient(index) <= 0) error stop 'Linear rating coefficient must be positive'
                cycle
            end if
            outlet_slope(index) = downstream_water_surface_slope
            if (field_count == 5 .or. field_count == 8) then
                select case (trim(fields(field_count - 1)))
                case ('bankfull')
                    outlet_slope(index) = 0
                    outlet_offset(index) = numeric_setting(fields(field_count))
                case ('slope')
                    outlet_slope(index) = numeric_setting(fields(field_count))*0.001_real64
                    if (outlet_slope(index) <= 0) error stop 'Outlet slope must be positive'
                case default
                    error stop 'Expected bankfull offset or slope in downstream definition'
                end select
            end if
            if (field_count == 5) cycle
            fields(3:7) = fields(4:8)
            select case (trim(fields(3)))
            case ('discharge')
                boundary_condition(index) = boundary_discharge
            case ('stage')
                boundary_condition(index) = boundary_stage
            case default
                error stop 'Unknown river condition; expected discharge or stage'
            end select
            select case (trim(fields(4)))
            case ('instantaneous')
                boundary_mode(index) = series_instantaneous
            case ('interpolated')
                boundary_mode(index) = series_interpolated
            case default
                error stop 'Unknown river mode; expected instantaneous or interpolated'
            end select
            if (.not. valid_identifier(trim(fields(5)))) error stop 'Invalid river series identifier'
            boundary_series_index(index) = index
            call read_series_into_bank( &
                & trim(input_directory)//'boundary_series/'//trim(fields(5))//'.txt', &
                & boundary_series_time, &
                & boundary_series_value, &
                & boundary_series_offset(index), &
                & boundary_series_count(index), &
                & end_time, &
                & boundary_mode(index))
        end do
        close (input_unit)
    end subroutine read_boundary_data
end module boundary_io
