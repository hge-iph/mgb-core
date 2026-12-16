module river_assimilation
    use config, only: model_timestep
    use forcing, only: &
        & assimilation_catchment, &
        & assimilation_series_count, &
        & assimilation_series_index, &
        & assimilation_series_offset, &
        & assimilation_series_time, &
        & assimilation_series_value, &
        & assimilation_response_time
    use state, only: &
        & assimilation_flow, &
        & assimilation_requested_volume, &
        & assimilation_accepted_volume, &
        & assimilation_unmet_volume, &
        & assimilation_added_volume, &
        & assimilation_withdrawn_volume
    use, intrinsic :: iso_fortran_env, only: real64
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use river_series, only: instantaneous_sample
    implicit none
    private
    public :: assimilation_integral, observation_is_available, assimilation_value
    public :: discharge_correction_volume, record_assimilation_correction
contains
    pure integer function assimilation_sample( &
        & index, &
        & time) result(sample)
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

    pure logical function observation_is_available( &
        & index, &
        & time) result(active)
        integer, intent(in) :: index
        real(real64), intent(in) :: time
        active = assimilation_sample(index, time) > 0
    end function observation_is_available

    pure function assimilation_value( &
        & index, &
        & time) result(value)
        integer, intent(in) :: index
        real(real64), intent(in) :: time
        real(real64) :: value
        integer :: sample
        sample = assimilation_sample(index, time)
        value = 0
        if (sample > 0) value = assimilation_series_value(sample)
    end function assimilation_value

    pure function assimilation_integral( &
        & index, &
        & start_time, &
        & end_time) result(volume)
        integer, intent(in) :: index
        real(real64), intent(in) :: start_time
        real(real64), intent(in) :: end_time
        real(real64) :: volume
        volume = assimilation_value(index, start_time)*(end_time - start_time)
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
        logical :: observed
        integer :: i_catch

        i_catch = assimilation_catchment(index)
        observed = observation_is_available(index, start_time)
        trial = assimilation_flow(i_catch)
        if (observed) then
            observed_q = assimilation_integral(index, start_time, start_time + duration)/duration
            gain = duration/(duration + assimilation_response_time(index))
            trial = trial + gain*(observed_q - simulated_q)
            if (.not. ieee_is_finite(trial)) error stop 'Nonfinite discharge correction; check observations and f'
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

end module river_assimilation
