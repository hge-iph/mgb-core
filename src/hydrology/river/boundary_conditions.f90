module river_prescribed_boundary
    use config, only: &
        & model_timestep, &
        & simulation_origin_time, &
        & assimilation_min_consecutive_observations, &
        & series_instantaneous, &
        & series_constant
    use forcing, only: &
        & boundary_catchment, &
        & boundary_index_by_catchment, &
        & boundary_timescale, &
        & boundary_proportional_gain, &
        & boundary_constant_value, &
        & boundary_mode, &
        & boundary_series_count, &
        & boundary_series_index, &
        & boundary_series_offset, &
        & boundary_series_time, &
        & boundary_series_value
    use state, only: &
        & assimilation_flow, &
        & assimilation_previous_error, &
        & assimilation_observation_count, &
        & assimilation_sample_time, &
        & requested_volume, &
        & accepted_volume, &
        & unmet_volume, &
        & added_volume, &
        & withdrawn_volume
    use, intrinsic :: iso_fortran_env, only: real64
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use river_series, only: &
        & series_value, &
        & series_integral
    implicit none
    private
    public :: boundary_value, boundary_integral, boundary_is_active, discharge_correction_volume, record_correction
    public :: assimilation_is_active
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

    logical function assimilation_is_active( &
        & index, &
        & time) result(active)
        integer, intent(in) :: index
        real(real64), intent(in) :: time
        integer :: cell
        integer :: sample
        integer :: first
        real(real64) :: sample_time
        real(real64) :: tolerance
        logical :: observed

        observed = boundary_is_active(index, time)
        active = observed
        ! Interpolation deliberately supplies a continuous target. Hydraulic outlets use boundary_is_active directly.
        if (boundary_mode(index) /= series_instantaneous) return
        cell = boundary_catchment(index)
        if (boundary_index_by_catchment(cell) /= index) return
        sample_time = floor((time + 1.e-7_real64)/model_timestep)*real(model_timestep, real64) + simulation_origin_time
        tolerance = max(1.e-6_real64, 4*spacing(sample_time))
        if (abs(sample_time - assimilation_sample_time(cell)) > tolerance) then
            if (.not. observed) then
                assimilation_observation_count(cell) = 0
            elseif (abs(sample_time - assimilation_sample_time(cell) - model_timestep) <= tolerance) then
                assimilation_observation_count(cell) = min(assimilation_observation_count(cell), &
                    & huge(assimilation_observation_count(cell)) - 1) + 1
            else
                ! Supplied pre-start samples can establish a window without requiring a warm-up run.
                sample = instantaneous_sample(index, time)
                first = boundary_series_offset(boundary_series_index(index))
                assimilation_observation_count(cell) = 1
                do while (sample > first .and. &
                    & assimilation_observation_count(cell) < assimilation_min_consecutive_observations)
                    if (abs(boundary_series_time(sample) - boundary_series_time(sample - 1) - model_timestep) > &
                        & tolerance) exit
                    assimilation_observation_count(cell) = assimilation_observation_count(cell) + 1
                    sample = sample - 1
                end do
            end if
            assimilation_sample_time(cell) = sample_time
        end if
        active = observed .and. assimilation_observation_count(cell) >= assimilation_min_consecutive_observations
    end function assimilation_is_active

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
        real(real64) :: finish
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
            ! Coverage is validated at load. A sum of fractional substeps may overshoot the final knot by one ulp.
            finish = end_time
            if (end_time - boundary_series_time(last) <= 2*spacing(end_time)) finish = min(end_time, boundary_series_time(last))
            volume = series_integral(boundary_series_time(first:last), boundary_series_value(first:last), start_time, &
                & finish, boundary_mode(index))
        end if
    end function boundary_integral
    ! Requested and available water share continuity units [m3]. Only applied water feeds back.
    function discharge_correction_volume( &
        & index, &
        & start_time, &
        & duration, &
        & simulated_q, &
        & available_volume) result(applied)
        integer, intent(in) :: index
        real(real64), intent(in) :: start_time
        real(real64), intent(in) :: duration
        real(real64), intent(in) :: simulated_q
        real(real64), intent(in) :: available_volume
        real(real64) :: applied
        real(real64) :: observed_q
        real(real64) :: trial
        real(real64) :: gain
        real(real64) :: error
        logical :: observed
        integer :: i_catch

        i_catch = boundary_catchment(index)
        observed = assimilation_is_active(index, start_time)
        trial = assimilation_flow(i_catch)
        if (observed) then
            observed_q = boundary_integral(index, start_time, start_time + duration)/duration
            gain = duration/max(duration, boundary_timescale(index))
            trial = trial + gain*(observed_q - simulated_q)
            if (boundary_proportional_gain(index) > 0) then
                error = observed_q - simulated_q
                trial = trial + boundary_proportional_gain(index)*(error - assimilation_previous_error(i_catch))
                if (.not. ieee_is_finite(trial)) error stop 'Nonfinite PI correction; check observation gains and timescale'
                assimilation_previous_error(i_catch) = error
            end if
        end if
        applied = max(-available_volume, duration*trial)
        call record_correction( &
            & index, &
            & trial*duration, &
            & applied)
        ! Missing observations freeze the estimate, including during a water shortage.
        if (observed) assimilation_flow(i_catch) = applied/duration
    end function discharge_correction_volume

    subroutine record_correction( &
        & index, &
        & requested, &
        & applied)
        integer, intent(in) :: index
        real(real64), intent(in) :: requested
        real(real64), intent(in) :: applied
        requested_volume(index) = requested_volume(index) + requested
        accepted_volume(index) = accepted_volume(index) + applied
        unmet_volume(index) = unmet_volume(index) + (requested - applied)
        added_volume(index) = added_volume(index) + max(applied, 0.0_real64)
        withdrawn_volume(index) = withdrawn_volume(index) + max(-applied, 0.0_real64)
    end subroutine record_correction
end module river_prescribed_boundary
