program connection_contracts
    use, intrinsic :: iso_fortran_env, only: &
        & real64
    use configuration_types, only: &
        & io_settings, &
        & run_settings, &
        & gravity
    use geometry_types, only: &
        & catchment_geometry, &
        & river_geometry
    use river_types, only: &
        & connection_geometry, &
        & connection_state, &
        & connection_open, &
        & connection_overbank
    use river_lateral_connections, only: &
        & compute_connection_discharge, &
        & compute_connection_timestep
    use connection_io, only: &
        & read_connection_table, &
        & read_connection_state, &
        & write_connection_state
    implicit none
    type(io_settings) :: io
    type(run_settings) :: settings
    type(catchment_geometry) :: basin
    type(river_geometry) :: channels
    type(connection_geometry) :: geometry
    type(connection_geometry) :: reordered
    type(connection_state) :: state
    type(connection_state) :: restored
    real(real64) :: depth(2)
    real(real64) :: surface(2)
    real(real64) :: previous(3)
    real(real64) :: dt
    integer :: input_unit
    integer :: i_step
    character(64) :: failure

    call get_command_argument(1, failure)
    io%input_directory = './input/'
    settings%first_subbasin = 1
    settings%last_subbasin = 1
    basin%catchment_count = 2
    if (failure == 'endpoint') basin%catchment_count = 3
    allocate (basin%catchment_subbasin(basin%catchment_count))
    basin%catchment_subbasin = 1
    if (failure == 'invalid_inactive') basin%catchment_subbasin(2) = 2
    allocate (channels%bankfull_depth(basin%catchment_count))
    channels%bankfull_depth = 1
    depth = 0
    surface = 0
    dt = 100
    call compute_connection_discharge( &
        & geometry, &
        & channels%bankfull_depth, &
        & depth, &
        & surface, &
        & dt, &
        & state)
    call compute_connection_timestep( &
        & geometry, &
        & surface, &
        & 0.5_real64, &
        & dt)
    if (dt /= 100 .or. allocated(state%discharge)) error stop 'Disabled connections changed routing state'

    open (newunit=input_unit, file='input/floodplain_connections.txt', status='replace')
    write (input_unit, '(a)') '# connection_id from to mode width_m distance_m manning_n sill_elevation_m'
    select case (trim(failure))
    case ('invalid_geometry')
        write (input_unit, '(a)') 'first 1 2 open -10 100 0.03 0'
    case ('invalid_endpoint')
        write (input_unit, '(a)') 'first 1 3 open 10 100 0.03 0'
    case ('invalid_mode')
        write (input_unit, '(a)') 'first 1 2 other 10 100 0.03 0'
    case ('invalid_finite')
        write (input_unit, '(a)') 'first 1 2 open 10 100 NaN 0'
    case ('invalid_duplicate')
        write (input_unit, '(a)') 'first 1 2 open 10 100 0.03 0'
        write (input_unit, '(a)') 'first 2 1 open 10 100 0.03 0'
    case ('invalid_repetition')
        write (input_unit, '(a)') 'first 1 2 open 10 100 2*0.03 0'
    case default
        write (input_unit, '(a)') 'first 1 2 open 10 100 0.03 0'
        write (input_unit, '(a)') 'second 1 2 open 20 50 0.06 0.1'
        write (input_unit, '(a)') 'overbank 1 2 overbank 10 100 0.03 0'
    end select
    close (input_unit)
    call read_connection_table( &
        & io, &
        & settings, &
        & basin, &
        & channels, &
        & geometry, &
        & state)
    if (index(trim(failure), 'invalid_') == 1) stop 0
    if (geometry%count /= 3 .or. size(state%discharge) /= 3) error stop 'Faces were limited to catchment count'
    if (any(state%discharge /= 0)) error stop 'Connection initial state'
    if (geometry%mode(1) /= connection_open .or. geometry%mode(3) /= connection_overbank) error stop 'Connection modes'

    if (len_trim(failure) > 0) then
        if (failure /= 'missing') then
            call write_connection_state( &
                & './', &
                & 'failure', &
                & geometry, &
                & state)
            select case (trim(failure))
            case ('ids_only')
                geometry%connection_id = geometry%connection_id([3, 1, 2])
            case ('orientation')
                geometry%from_catchment(1) = 2
                geometry%to_catchment(1) = 1
            case ('endpoint')
                geometry%to_catchment(1) = 3
            case ('mode')
                geometry%mode(1) = connection_overbank
            case ('width')
                geometry%width(1) = nearest(geometry%width(1), 1._real64)
            case ('distance')
                geometry%distance(1) = nearest(geometry%distance(1), 1._real64)
            case ('roughness')
                geometry%manning_n(1) = nearest(geometry%manning_n(1), 1._real64)
            case ('sill')
                geometry%sill_elevation(1) = 0.1_real64
            case default
                open (newunit=input_unit, file='connection_state_failure.txt', status='replace')
                if (failure /= 'old_format') write (input_unit, '(a)') 'MGB_CONNECTION_STATE_V1'
                write (input_unit, '(a)') 'first 1 2 1 10 100 0.03 0 1'
                select case (trim(failure))
                case ('mismatch')
                    write (input_unit, '(a)') 'unknown 1 2 1 20 50 0.06 0.1 2'
                case ('duplicate')
                    write (input_unit, '(a)') 'first 1 2 1 10 100 0.03 0 2'
                case ('missing_id')
                    write (input_unit, '(a)') 'second 1 2 1 20 50 0.06 0.1 2'
                case ('nonfinite_state')
                    write (input_unit, '(a)') 'second 1 2 1 20 50 0.06 0.1 NaN'
                case ('nonfinite_geometry')
                    write (input_unit, '(a)') 'second 1 2 1 NaN 50 0.06 0.1 2'
                case ('malformed_state')
                    write (input_unit, '(a)') 'second 1 2 1 20 50 0.06 0.1 /'
                case ('repeated_state')
                    write (input_unit, '(a)') 'second 1 2 1 20 50 0.06 0.1 2*5'
                case ('comment_state')
                    write (input_unit, '(a)') 'second 1 2 1 20 50 0.06 0.1 2!hidden'
                case ('overlong_state')
                    write (input_unit, '(a)') 'second 1 2 1 20 50 0.06 0.1 2'//repeat(' ', 4096)//'3'
                case ('trailing_state')
                    write (input_unit, '(a)') 'second 1 2 1 20 50 0.06 0.1 2 3'
                case ('short_state')
                    write (input_unit, '(a)') 'second 2'
                end select
                close (input_unit)
            end select
        end if
        call read_connection_state( &
            & './', &
            & 'failure', &
            & geometry, &
            & restored)
        stop 0
    end if

    depth = [0.8_real64, 0.2_real64]
    surface = depth
    call propose_flow()
    if (state%discharge(1) <= 0) error stop 'Open connection blocked below bankfull'
    if (state%discharge(3) /= 0) error stop 'Overbank connection passed below bankfull'
    if (state%discharge(1) == state%discharge(2)) error stop 'Per-face geometry ignored'
    previous = state%discharge
    call propose_flow()
    if (state%discharge(1) <= previous(1)) error stop 'Accepted connection history was reset'

    state%discharge = 0
    depth = [0.2_real64, 1.2_real64]
    surface = depth
    call propose_flow()
    if (any(state%discharge >= 0)) error stop 'Reverse donor or reverse overbank gate'
    state%discharge = 0
    depth = [1.2_real64, 0.2_real64]
    surface = depth
    call propose_flow()
    if (state%discharge(3) <= 0) error stop 'Overbank connection blocked above bankfull'

    ! A dry face discards stale momentum instead of leaking it to a later wet interval.
    surface = -1
    call propose_flow()
    if (any(state%discharge /= 0)) error stop 'Dry connection retained flow'
    surface = [-0.1_real64, 0.2_real64]
    state%discharge = 100
    call propose_flow()
    if (any(state%discharge /= 0)) error stop 'Inertial flow used a donor below the sill'
    surface = 0.5_real64
    state%discharge = 1
    previous = state%discharge
    call propose_flow()
    if (state%discharge(1) <= 0 .or. state%discharge(1) >= previous(1)) error stop 'Equal-stage friction history'

    surface = [1._real64, 0.2_real64]
    dt = 100
    call compute_connection_timestep( &
        & geometry, &
        & surface, &
        & 0.5_real64, &
        & dt)
    if (abs(dt - 0.5_real64*50/sqrt(gravity*0.9_real64)) > 1.e-12_real64) error stop 'Per-face CFL bound'

    geometry%width(1) = nearest(geometry%width(1), 1._real64)
    geometry%distance(2) = 50.123456789012344_real64
    geometry%manning_n(2) = nearest(geometry%manning_n(2), 1._real64)
    geometry%sill_elevation(3) = -0.12345678901234567_real64
    state%discharge = [0.12345678901234567_real64, -5.43210987654321_real64, 0._real64]
    call write_connection_state( &
        & './', &
        & 'roundtrip', &
        & geometry, &
        & state)
    reordered = geometry
    reordered%connection_id = geometry%connection_id([3, 1, 2])
    reordered%from_catchment = geometry%from_catchment([3, 1, 2])
    reordered%to_catchment = geometry%to_catchment([3, 1, 2])
    reordered%mode = geometry%mode([3, 1, 2])
    reordered%width = geometry%width([3, 1, 2])
    reordered%distance = geometry%distance([3, 1, 2])
    reordered%manning_n = geometry%manning_n([3, 1, 2])
    reordered%sill_elevation = geometry%sill_elevation([3, 1, 2])
    call read_connection_state( &
        & './', &
        & 'roundtrip', &
        & reordered, &
        & restored)
    if (any(restored%discharge /= state%discharge([3, 1, 2]))) error stop 'Restart was not keyed by connection ID'

    ! Repeat the same hydraulic sequence after serialization and compare the complete face history.
    depth = [1.2_real64, 0.2_real64]
    surface = depth
    state%discharge = 0
    do i_step = 1, 3
        call propose_flow()
    end do
    call write_connection_state( &
        & './', &
        & 'split', &
        & geometry, &
        & state)
    call read_connection_state( &
        & './', &
        & 'split', &
        & geometry, &
        & restored)
    do i_step = 1, 4
        call propose_flow()
        call compute_connection_discharge( &
            & geometry, &
            & channels%bankfull_depth, &
            & depth, &
            & surface, &
            & 1._real64, &
            & restored)
    end do
    if (any(restored%discharge /= state%discharge)) error stop 'Split restart changed inertial history'

contains

    subroutine propose_flow()
        call compute_connection_discharge( &
            & geometry, &
            & channels%bankfull_depth, &
            & depth, &
            & surface, &
            & 1._real64, &
            & state)
    end subroutine propose_flow

end program connection_contracts
