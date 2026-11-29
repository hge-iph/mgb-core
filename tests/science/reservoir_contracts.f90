program reservoir_contracts
    use, intrinsic :: iso_fortran_env, only: real32, real64
    use reservoir_types, only: &
        & reservoir_data, &
        & allocate_reservoir_data
    use river_types, only: &
        & river_boundaries, &
        & allocate_river_boundaries
    use reservoir_operation, only: &
        & initialize_reservoir_mapping, &
        & prepare_reservoir_coupling, &
        & compute_reservoir_releases, &
        & prepare_reservoir_constraints
    implicit none
    type(reservoir_data) :: data
    type(river_boundaries) :: boundaries
    integer :: subbasins(2)
    real(real32) :: previous_discharge(2)
    real(real64) :: volume_table(2, 2)

    subbasins = [1, 1]
    call allocate_reservoir_data( &
        & data, &
        & 2)
    call allocate_river_boundaries( &
        & boundaries, &
        & 2, &
        & 0, &
        & 2)
    call initialize_reservoir_mapping( &
        & data)
    call prepare_reservoir_coupling( &
        & data, &
        & subbasins, &
        & 1, &
        & 1, &
        & boundaries%reservoirs)
    previous_discharge = 8._real32
    volume_table = 100._real64
    call compute_reservoir_releases( &
        & data, &
        & previous_discharge, &
        & 1, &
        & 900._real64, &
        & 3600._real64, &
        & boundaries%reservoirs)
    if (any(boundaries%reservoirs%release_active)) error stop 'Disabled reservoirs require no outflow array'
    call prepare_reservoir_constraints( &
        & data, &
        & volume_table, &
        & 1, &
        & boundaries%reservoirs)
    if (any(boundaries%reservoirs%storage_limit_active)) error stop 'Disabled reservoir has storage constraint'

    data%reservoir_count = 1
    data%reservoir_index_by_catchment(1) = 1
    data%reservoir_start_timestep(1) = 2
    allocate (data%reservoir_outflow(2, 1))
    call prepare_reservoir_coupling( &
        & data, &
        & subbasins, &
        & 1, &
        & 1, &
        & boundaries%reservoirs)
    data%reservoir_outflow(1, 1) = 4._real64
    data%reservoir_outflow(2, 1) = -1._real64
    call compute_reservoir_releases( &
        & data, &
        & previous_discharge, &
        & 1, &
        & 900._real64, &
        & 3600._real64, &
        & boundaries%reservoirs)
    if (.not. boundaries%reservoirs%release_active(1)) error stop 'Prescribed release activation'
    if (boundaries%reservoirs%requested_release(1) /= 7._real64) error stop 'Same-step quarter-interval release'
    if (boundaries%reservoirs%release_active(2)) error stop 'Release leaked to another catchment'
    call prepare_reservoir_constraints( &
        & data, &
        & volume_table, &
        & 1, &
        & boundaries%reservoirs)
    if (boundaries%reservoirs%storage_limit_active(1)) error stop 'Premature storage constraint'
    call prepare_reservoir_constraints( &
        & data, &
        & volume_table, &
        & 2, &
        & boundaries%reservoirs)
    if (.not. boundaries%reservoirs%storage_limit_active(1)) error stop 'Storage constraint activation'
    if (boundaries%reservoirs%maximum_storage(1) /= 100._real64) error stop 'Storage constraint volume'
    call compute_reservoir_releases( &
        & data, &
        & previous_discharge, &
        & 2, &
        & 3600._real64, &
        & 3600._real64, &
        & boundaries%reservoirs)
    if (any(boundaries%reservoirs%release_active)) error stop 'Missing prescribed flow overrides hydraulics'

    data%reservoir_outflow(2, 1) = 0._real64
    call compute_reservoir_releases( &
        & data, &
        & previous_discharge, &
        & 2, &
        & 3600._real64, &
        & 3600._real64, &
        & boundaries%reservoirs)
    if (.not. boundaries%reservoirs%release_active(1)) error stop 'Zero prescribed release is valid'
    if (boundaries%reservoirs%requested_release(1) /= 0._real64) error stop 'Final-interval release target'
    if (any(previous_discharge /= 8._real32)) error stop 'Reservoir method mutated outer-step history'
    ! An inactive mapped reservoir must not read its unavailable forcing or history.
    subbasins = [1, 2]
    data%reservoir_index_by_catchment(2) = 2
    call prepare_reservoir_coupling( &
        & data, &
        & subbasins, &
        & 1, &
        & 1, &
        & boundaries%reservoirs)
    call compute_reservoir_releases( &
        & data, &
        & previous_discharge, &
        & 1, &
        & 900._real64, &
        & 3600._real64, &
        & boundaries%reservoirs)
    if (boundaries%reservoirs%release_active(2)) error stop 'Inactive mapped reservoir was evaluated'
    if (size(data%active_catchments) /= 1) error stop 'Reservoir activity filter'
end program reservoir_contracts
