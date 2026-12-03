program reservoir_contracts
    use, intrinsic :: iso_fortran_env, only: real64
    use forcing, only: reservoir_outflow
    use parameters, only: &
        & reservoir_index_by_catchment, &
        & reservoir_start_timestep, &
        & volume_table
    use state, only: previous_outer_discharge
    use reservoirs, only: &
        & apply_reservoir_release, &
        & apply_reservoir_limit
    implicit none
    real(real64) :: q
    real(real64) :: volume

    allocate (reservoir_index_by_catchment(2))
    reservoir_index_by_catchment = 0
    q = 8
    call apply_reservoir_release( &
        & 2, &
        & 1, &
        & 900._real64, &
        & 3600._real64, &
        & q)
    if (q /= 8) error stop 'Inactive reservoir changed flow'
    allocate (reservoir_outflow(2, 1))
    allocate (previous_outer_discharge(2))
    allocate (reservoir_start_timestep(2))
    allocate (volume_table(2, 2))
    reservoir_index_by_catchment(1) = 1
    previous_outer_discharge = 8
    reservoir_outflow(:, 1) = [4._real64, -1._real64]
    call apply_reservoir_release( &
        & 1, &
        & 1, &
        & 900._real64, &
        & 3600._real64, &
        & q)
    if (q /= 7) error stop 'Quarter-interval release'
    call apply_reservoir_release( &
        & 1, &
        & 2, &
        & 3600._real64, &
        & 3600._real64, &
        & q)
    if (q /= 7) error stop 'Missing release target'
    reservoir_outflow(2, 1) = 0
    call apply_reservoir_release( &
        & 1, &
        & 2, &
        & 3600._real64, &
        & 3600._real64, &
        & q)
    if (q /= 0) error stop 'Zero target is valid'
    if (any(previous_outer_discharge /= 8)) error stop 'Release changed history'
    reservoir_start_timestep = 2
    volume_table = 100
    volume = 150
    call apply_reservoir_limit( &
        & 1, &
        & 1, &
        & volume)
    if (volume /= 150) error stop 'Premature storage constraint'
    call apply_reservoir_limit( &
        & 1, &
        & 2, &
        & volume)
    if (volume /= 100) error stop 'Bankfull cap'
end program reservoir_contracts
