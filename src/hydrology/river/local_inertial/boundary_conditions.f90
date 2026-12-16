module river_inertial_boundary_conditions
    use config, only: &
        & model_timestep, &
        & series_instantaneous
    use forcing, only: &
        & boundary_mode, &
        & boundary_series_count, &
        & boundary_series_index, &
        & boundary_series_offset, &
        & boundary_series_time, &
        & boundary_series_value, &
        & outlet_rating_coefficient, &
        & outlet_rating_threshold
    use state, only: &
        & boundary_requested_volume, &
        & boundary_accepted_volume, &
        & boundary_unmet_volume, &
        & boundary_exported_volume, &
        & boundary_imported_volume
    use, intrinsic :: iso_fortran_env, only: real64
    use river_series, only: &
        & instantaneous_sample, &
        & series_value, &
        & series_integral
    implicit none
    private
    public :: boundary_value, boundary_integral, boundary_is_active, record_boundary_exchange, linear_rating_discharge
contains
    pure function linear_rating_discharge( &
        & index, &
        & elevation) result(discharge)
        integer, intent(in) :: index
        real(real64), intent(in) :: elevation
        real(real64) :: discharge
        discharge = max(outlet_rating_coefficient(index)*(elevation - outlet_rating_threshold(index)), 0._real64)
    end function linear_rating_discharge

    pure integer function boundary_sample( &
        & index, &
        & time) result(sample)
        integer, intent(in) :: index
        real(real64), intent(in) :: time
        integer :: first
        integer :: last
        integer :: series_index
        series_index = boundary_series_index(index)
        first = boundary_series_offset(series_index)
        last = first + boundary_series_count(series_index) - 1
        sample = instantaneous_sample(boundary_series_time(first:last), time, real(model_timestep, real64))
        if (sample > 0) sample = first + sample - 1
    end function boundary_sample

    pure logical function boundary_is_active( &
        & index, &
        & time) result(active)
        integer, intent(in) :: index
        real(real64), intent(in) :: time

        active = .true.
        if (boundary_mode(index) == series_instantaneous) active = boundary_sample(index, time) > 0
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
        if (boundary_mode(index) == series_instantaneous) then
            sample = boundary_sample(index, time)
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
        real(real64) :: finish
        integer :: first
        integer :: last
        integer :: series_index
        if (boundary_mode(index) == series_instantaneous) then
            volume = boundary_value(index, start_time)*(end_time - start_time)
        else
            series_index = boundary_series_index(index)
            first = boundary_series_offset(series_index)
            last = first + boundary_series_count(series_index) - 1
            ! Coverage is validated at load. A sum of fractional substeps may overshoot the final knot by one ulp.
            finish = end_time
            if (end_time - boundary_series_time(last) <= 2*spacing(end_time)) finish = min(end_time, boundary_series_time(last))
            volume = series_integral(boundary_series_time(first:last), boundary_series_value(first:last), start_time, &
                & finish, boundary_mode(index))
        end if
    end function boundary_integral
    subroutine record_boundary_exchange( &
        & index, &
        & requested, &
        & applied)
        integer, intent(in) :: index
        real(real64), intent(in) :: requested
        real(real64), intent(in) :: applied
        boundary_requested_volume(index) = boundary_requested_volume(index) + requested
        boundary_accepted_volume(index) = boundary_accepted_volume(index) + applied
        boundary_unmet_volume(index) = boundary_unmet_volume(index) + (requested - applied)
        boundary_exported_volume(index) = boundary_exported_volume(index) + max(applied, 0.0_real64)
        boundary_imported_volume(index) = boundary_imported_volume(index) + max(-applied, 0.0_real64)
    end subroutine record_boundary_exchange
end module river_inertial_boundary_conditions
