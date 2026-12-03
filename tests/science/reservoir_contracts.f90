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
    call check_preparation
contains

    subroutine check_preparation
        use config, only: &
            & catchment_count, &
            & reservoir_count, &
            & timestep_count, &
            & input_directory
        use attributes, only: &
            & floodplain_elevation, &
            & floodplain_point_count
        use parameters, only: &
            & area_table, &
            & stage_table, &
            & routing_downstream_catchment, &
            & upstream_topology
        use state, only: &
            & day, &
            & month, &
            & year
        use runner, only: prepare_reservoir_inputs
        use reservoirs, only: initialize_reservoir_state
        integer :: unit

        catchment_count = 3
        reservoir_count = 3
        timestep_count = 3
        input_directory = './reservoir-contract-'
        year = 2001
        month = 1
        day = 2
        deallocate (reservoir_outflow)
        deallocate (reservoir_index_by_catchment)
        deallocate (reservoir_start_timestep)
        deallocate (volume_table)
        allocate (reservoir_index_by_catchment(3))
        allocate (reservoir_start_timestep(3))
        allocate (volume_table(4, 3))
        allocate (stage_table(4, 3))
        allocate (area_table(4, 3))
        allocate (upstream_topology(3, 4))
        allocate (routing_downstream_catchment(3))
        allocate (floodplain_point_count(3))
        allocate (floodplain_elevation(2, 3))
        routing_downstream_catchment = [-1, 1, 1]
        upstream_topology = 0
        upstream_topology(1, 1:2) = [1, 2]
        floodplain_point_count = 2
        floodplain_elevation(1, :) = 1.5
        floodplain_elevation(2, :) = 2.8
        stage_table(2, :) = 0
        stage_table(3, :) = 1.5
        area_table = 0.01_real64
        volume_table(2, :) = 100
        volume_table(3, :) = 300
        volume_table(4, :) = 400
        open (newunit=unit, file=trim(input_directory)//'reservoir_config.txt', status='replace')
        write (unit, '(a)') 'dam 10 1 1 2 1 2', 'off 11 0 0 1 3', 'empty 12 1 1 0'
        close (unit)
        open (newunit=unit, file=trim(input_directory)//'reservoir_outflow.txt', status='replace')
        write (unit, '(a)') '2001 1 1 8 -1 -1', '2001 1 2 -1 -1 -1', '2001 1 3 0 9 -1', '2001 1 4 6 -1 -1'
        close (unit)
        call initialize_reservoir_state
        call prepare_reservoir_inputs
        if (any(reservoir_index_by_catchment /= [1, 0, 0])) error stop 'Reservoir dam mapping'
        if (any(routing_downstream_catchment /= [-2, -2, 1])) error stop 'Reservoir topology preparation'
        if (any(abs(volume_table(3, 1:2) - 15100) > 1.e-8_real64)) error stop 'Lake volume preparation'
        if (any(abs(volume_table(4, 1:2) - 25100) > 1.e-8_real64)) error stop 'Legacy elevation rounding'
        if (volume_table(3, 3) /= 300) error stop 'Inactive reservoir changed geometry'
        if (any(reservoir_outflow(:, 1) /= [-1._real64, 0._real64, 6._real64])) error stop 'Outflow date alignment'
        if (reservoir_start_timestep(1) /= 3) error stop 'First positive reservoir observation'
        open (newunit=unit, file=trim(input_directory)//'reservoir_outflow.txt', status='old')
        close (unit, status='delete')
        open (newunit=unit, file=trim(input_directory)//'reservoir_config.txt', status='replace')
        write (unit, '(a)') 'dam 10 0 1 2 1 2', 'off 11 0 0 1 3', 'empty 12 1 1 0'
        close (unit)
        volume_table(3, :) = 300
        volume_table(4, :) = 400
        area_table(3:4, :) = 0.03_real64
        deallocate (reservoir_outflow)
        call initialize_reservoir_state
        call prepare_reservoir_inputs
        if (any(reservoir_index_by_catchment /= 0)) error stop 'Disabled reservoir was mapped'
        if (any(reservoir_outflow /= -1)) error stop 'Disabled reservoirs read outflows'
        if (any(abs(volume_table(3, 1:2) - 15100) > 1.e-8_real64)) error stop 'Independent lake flag'
        open (newunit=unit, file=trim(input_directory)//'reservoir_config.txt', status='old')
        close (unit, status='delete')
    end subroutine check_preparation

end program reservoir_contracts
