module river_prescribed_boundary
    use config, only: &
        & boundaries_enabled, &
        & boundary_discharge, &
        & boundary_stage, &
        & model_timestep, &
        & series_instantaneous, &
        & series_constant
    use forcing, only: &
        & boundary_catchment, &
        & boundary_condition, &
        & boundary_constant_value, &
        & boundary_id, &
        & boundary_mode, &
        & boundary_series_count, &
        & boundary_series_index, &
        & boundary_series_offset, &
        & boundary_series_time, &
        & boundary_series_value
    use state, only: &
        & boundary_discharge_active, &
        & boundary_discharge_value, &
        & boundary_stage_active, &
        & boundary_stage_value, &
        & requested_volume
    use, intrinsic :: iso_fortran_env, only: real64
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use river_series, only: &
        & series_value, &
        & series_integral
    implicit none
    private
    public :: boundary_value, boundary_integral, boundary_is_active, evaluate_boundary_conditions
contains
    pure integer function instantaneous_sample(index, time) result(sample)
        integer, intent(in) :: index
        real(real64), intent(in) :: time
        integer :: first
        integer :: last
        integer :: middle
        integer :: series_index
        real(real64) :: outer_start

        series_index = boundary_series_index(index)
        first = boundary_series_offset(series_index)
        last = first + boundary_series_count(series_index) - 1
        outer_start = floor((time + 1.e-7_real64)/model_timestep)*real(model_timestep, real64)
        sample = 0
        do while (first <= last)
            middle = first + (last - first)/2
            if (abs(boundary_series_time(middle) - outer_start) < 1.e-6_real64) then
                sample = middle
                return
            elseif (boundary_series_time(middle) < outer_start) then
                first = middle + 1
            else
                last = middle - 1
            end if
        end do
    end function instantaneous_sample

    pure logical function boundary_is_active(index, time) result(active)
        integer, intent(in) :: index
        real(real64), intent(in) :: time

        active = .true.
        if (boundary_mode(index) == series_instantaneous) active = instantaneous_sample(index, time) > 0
    end function boundary_is_active

    pure function boundary_value( &
        & index, &
        & time) result(value)
        integer, intent(in) :: index
        real(real64), intent(in) :: time
        real(real64) :: value
        integer :: first
        integer :: last
        integer :: series_index
        integer :: sample
        if (boundary_mode(index) == series_constant) then
            value = boundary_constant_value(index)
        elseif (boundary_mode(index) == series_instantaneous) then
            sample = instantaneous_sample(index, time)
            value = 0
            if (sample > 0) value = boundary_series_value(sample)
        else
            series_index = boundary_series_index(index)
            first = boundary_series_offset(series_index)
            last = first + boundary_series_count(series_index) - 1
            value = series_value(boundary_series_time(first:last), boundary_series_value(first:last), time, boundary_mode(index))
        end if
    end function boundary_value
    pure function boundary_integral( &
        & index, &
        & start_time, &
        & end_time) result(volume)
        integer, intent(in) :: index
        real(real64), intent(in) :: start_time
        real(real64), intent(in) :: end_time
        real(real64) :: volume
        integer :: first
        integer :: last
        integer :: series_index
        if (boundary_mode(index) == series_constant) then
            volume = boundary_constant_value(index)*(end_time - start_time)
        elseif (boundary_mode(index) == series_instantaneous) then
            volume = boundary_value(index, start_time)*(end_time - start_time)
        else
            series_index = boundary_series_index(index)
            first = boundary_series_offset(series_index)
            last = first + boundary_series_count(series_index) - 1
            volume = series_integral(boundary_series_time(first:last), boundary_series_value(first:last), start_time, &
                & end_time, boundary_mode(index))
        end if
    end function boundary_integral
    subroutine evaluate_boundary_conditions( &
        & start_time, &
        & end_time)
        real(real64), intent(in) :: start_time
        real(real64), intent(in) :: end_time
        integer :: index
        integer :: i_catch
        real(real64) :: volume
        boundary_discharge_active = .false.
        boundary_stage_active = .false.
        boundary_discharge_value = 0
        boundary_stage_value = 0
        if (boundaries_enabled /= 1) return
        if (.not. ieee_is_finite(start_time) .or. .not. ieee_is_finite(end_time)) error stop 'Nonfinite boundary evaluation time'
        if (end_time <= start_time) error stop 'Boundary interval must have positive duration'
        do index = 1, size(boundary_id)
            if (.not. boundary_is_active(index, start_time)) cycle
            i_catch = boundary_catchment(index)
            select case (boundary_condition(index))
            case (boundary_discharge)
                volume = boundary_integral(index, start_time, end_time)
                boundary_discharge_active(i_catch) = .true.
                boundary_discharge_value(i_catch) = volume/(end_time - start_time)
                requested_volume(index) = requested_volume(index) + volume
            case (boundary_stage)
                boundary_stage_active(i_catch) = .true.
                boundary_stage_value(i_catch) = boundary_value(index, start_time)
            end select
        end do
    end subroutine evaluate_boundary_conditions
end module river_prescribed_boundary
