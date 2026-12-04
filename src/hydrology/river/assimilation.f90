module river_assimilation
    use config, only: &
        & model_timestep, &
        & series_instantaneous, &
        & series_constant, &
        & simulation_origin_time, &
        & assimilation_timescale_fraction, &
        & assimilation_min_consecutive_observations
    use forcing, only: &
        & assimilation_catchment, &
        & assimilation_constant_value, &
        & assimilation_mode, &
        & assimilation_series_count, &
        & assimilation_series_index, &
        & assimilation_series_offset, &
        & assimilation_series_time, &
        & assimilation_series_value, &
        & assimilation_proportional_gain
    use state, only: &
        & assimilation_flow, &
        & assimilation_previous_error, &
        & assimilation_observation_count, &
        & assimilation_sample_time, &
        & assimilation_requested_volume, &
        & assimilation_accepted_volume, &
        & assimilation_unmet_volume, &
        & assimilation_added_volume, &
        & assimilation_withdrawn_volume
    use, intrinsic :: iso_fortran_env, only: real64
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use river_series, only: &
        & instantaneous_sample, &
        & series_value, &
        & series_integral
    implicit none
    private
    public :: assimilation_integral, observation_is_available
    public :: assimilation_value, assimilation_is_active, discharge_correction_volume, stage_correction_volume
contains
    pure integer function assimilation_sample(index, time) result(sample)
        integer, intent(in) :: index
        real(real64), intent(in) :: time
        integer :: first
        integer :: last
        integer :: series_index
        series_index = assimilation_series_index(index)
        first = assimilation_series_offset(series_index)
        last = first + assimilation_series_count(series_index) - 1
        sample = instantaneous_sample(assimilation_series_time(first:last), time, real(model_timestep, real64))
        if (sample > 0) sample = first + sample - 1
    end function assimilation_sample

    pure logical function observation_is_available(index, time) result(active)
        integer, intent(in) :: index
        real(real64), intent(in) :: time

        active = .true.
        if (assimilation_mode(index) == series_instantaneous) active = assimilation_sample(index, time) > 0
    end function observation_is_available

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

        observed = observation_is_available(index, time)
        active = observed
        ! Interpolation deliberately supplies a continuous target. Hydraulic outlets use boundary_is_active directly.
        if (assimilation_mode(index) /= series_instantaneous) return
        cell = assimilation_catchment(index)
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
                sample = assimilation_sample(index, time)
                first = assimilation_series_offset(assimilation_series_index(index))
                assimilation_observation_count(cell) = 1
                do while (sample > first .and. &
                    & assimilation_observation_count(cell) < assimilation_min_consecutive_observations)
                    if (abs(assimilation_series_time(sample) - assimilation_series_time(sample - 1) - model_timestep) > &
                        & tolerance) exit
                    assimilation_observation_count(cell) = assimilation_observation_count(cell) + 1
                    sample = sample - 1
                end do
            end if
            assimilation_sample_time(cell) = sample_time
        end if
        active = observed .and. assimilation_observation_count(cell) >= assimilation_min_consecutive_observations
    end function assimilation_is_active

    pure function assimilation_value( &
        & index, &
        & time) result(value)
        integer, intent(in) :: index
        real(real64), intent(in) :: time
        real(real64) :: value
        integer :: first
        integer :: last
        integer :: series_index
        integer :: sample
        if (assimilation_mode(index) == series_constant) then
            value = assimilation_constant_value(index)
        elseif (assimilation_mode(index) == series_instantaneous) then
            sample = assimilation_sample(index, time)
            value = 0
            if (sample > 0) value = assimilation_series_value(sample)
        else
            series_index = assimilation_series_index(index)
            first = assimilation_series_offset(series_index)
            last = first + assimilation_series_count(series_index) - 1
            value = series_value(assimilation_series_time(first:last), assimilation_series_value(first:last), &
                & time, assimilation_mode(index))
        end if
    end function assimilation_value
    pure function assimilation_integral( &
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
        if (assimilation_mode(index) == series_constant) then
            volume = assimilation_constant_value(index)*(end_time - start_time)
        elseif (assimilation_mode(index) == series_instantaneous) then
            volume = assimilation_value(index, start_time)*(end_time - start_time)
        else
            series_index = assimilation_series_index(index)
            first = assimilation_series_offset(series_index)
            last = first + assimilation_series_count(series_index) - 1
            ! Coverage is validated at load. A sum of fractional substeps may overshoot the final knot by one ulp.
            finish = end_time
            if (end_time - assimilation_series_time(last) <= 2*spacing(end_time)) &
                & finish = min(end_time, assimilation_series_time(last))
            volume = series_integral(assimilation_series_time(first:last), assimilation_series_value(first:last), start_time, &
                & finish, assimilation_mode(index))
        end if
    end function assimilation_integral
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

        i_catch = assimilation_catchment(index)
        observed = assimilation_is_active(index, start_time)
        trial = assimilation_flow(i_catch)
        if (observed) then
            observed_q = assimilation_integral(index, start_time, start_time + duration)/duration
            gain = duration/max(duration, assimilation_timescale_fraction*real(model_timestep, real64))
            trial = trial + gain*(observed_q - simulated_q)
            if (assimilation_proportional_gain(index) > 0) then
                error = observed_q - simulated_q
                trial = trial + assimilation_proportional_gain(index)*(error - assimilation_previous_error(i_catch))
                if (.not. ieee_is_finite(trial)) error stop 'Nonfinite PI correction; check observation gains and timescale'
                assimilation_previous_error(i_catch) = error
            end if
        end if
        applied = max(-available_volume, duration*trial)
        call record_assimilation_correction( &
            & index, &
            & trial*duration, &
            & applied)
        ! Missing observations freeze the estimate, including during a water shortage.
        if (observed) assimilation_flow(i_catch) = applied/duration
    end function discharge_correction_volume

    subroutine record_assimilation_correction( &
        & index, &
        & requested, &
        & applied)
        integer, intent(in) :: index
        real(real64), intent(in) :: requested
        real(real64), intent(in) :: applied
        assimilation_requested_volume(index) = assimilation_requested_volume(index) + requested
        assimilation_accepted_volume(index) = assimilation_accepted_volume(index) + applied
        assimilation_unmet_volume(index) = assimilation_unmet_volume(index) + (requested - applied)
        assimilation_added_volume(index) = assimilation_added_volume(index) + max(applied, 0.0_real64)
        assimilation_withdrawn_volume(index) = assimilation_withdrawn_volume(index) + max(-applied, 0.0_real64)
    end subroutine record_assimilation_correction
    function stage_correction_volume( &
        & index, &
        & start_time, &
        & duration, &
        & target, &
        & available_volume) result(applied)
        integer, intent(in) :: index
        real(real64), intent(in) :: start_time
        real(real64), intent(in) :: duration
        real(real64), intent(in) :: target
        real(real64), intent(in) :: available_volume
        real(real64) :: applied
        real(real64) :: requested
        integer :: cell
        logical :: observed
        cell = assimilation_catchment(index)
        observed = assimilation_is_active(index, start_time)
        if (observed) then
            requested = duration/(assimilation_timescale_fraction*real(model_timestep, real64) + duration) &
                & *(target - available_volume)
        else
            requested = duration*assimilation_flow(cell)
        end if
        applied = max(-available_volume, requested)
        call record_assimilation_correction( &
            & index, &
            & requested, &
            & applied)
        if (observed) assimilation_flow(cell) = applied/duration
    end function stage_correction_volume

end module river_assimilation
