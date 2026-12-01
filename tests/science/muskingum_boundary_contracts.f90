program muskingum_boundary_contracts
    use, intrinsic :: iso_fortran_env, only: real32, real64
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite, ieee_value, ieee_quiet_nan
    use configuration_types, only: &
        & run_settings, &
        & simulation_clock, &
        & io_settings
    use meteorology_types, only: atmospheric_forcing
    use land_types, only: &
        & soil_state, &
        & canopy_state, &
        & catchment_state
    use hotstart_io, only: &
        & read_hotstart, &
        & write_hotstart
    use geometry_types, only: &
        & catchment_geometry, &
        & river_geometry, &
        & allocate_catchment_geometry, &
        & allocate_river_geometry
    use river_types, only: &
        & river_parameters, &
        & river_boundaries, &
        & river_state, &
        & land_river_exchange, &
        & routing_options, &
        & allocate_river_parameters, &
        & allocate_river_state, &
        & allocate_land_river_exchange, &
        & boundary_discharge, &
        & series_constant, &
        & series_instantaneous, &
        & series_interval_mean
    use diagnostics_types, only: &
        & water_diagnostics, &
        & allocate_water_diagnostics
    use river_channel_routing, only: initialize_routing
    use river_step, only: advance_river_system
    use river_prescribed_boundary, only: boundary_integral
    implicit none
    type :: river_case
        type(run_settings) :: settings
        type(catchment_geometry) :: basin
        type(river_geometry) :: channels
        type(river_parameters) :: coefficients
        type(river_boundaries) :: boundaries
        type(river_state) :: state
        type(land_river_exchange) :: exchange
        type(routing_options) :: options
        type(water_diagnostics) :: diagnostics
    end type river_case
    type(river_case) :: model
    type(river_case) :: split
    real(real64) :: opening
    real(real64) :: expected
    real(real64) :: first_volume
    real(real64) :: full_volume
    real(real64) :: k
    real(real64) :: x
    real(real64) :: initial_profile(2)
    integer :: mode
    integer :: step
    character(32) :: option

    call get_command_argument(1,option)
    call check_restart( &
        & option)
    if (len_trim(option) > 0) stop

    call check_admissible_parameters

    do mode = series_constant, series_interval_mean
        call prepare( &
            & model, &
            & mode)
        opening = storage(model)
        expected = boundary_integral(model%boundaries%prescribed, 1, 0.0_real64, 4.0_real64)
        call advance( &
            & model, &
            & 1)
        call close( &
            & model%diagnostics%river%requested_volume(1), &
            & expected, &
            & 'Exact requested boundary integral')
        call close( &
            & model%diagnostics%river%accepted_volume(1), &
            & expected, &
            & 'Exact accepted boundary integral')
        call close( &
            & storage(model), &
            & opening+20-outlet_volume(model), &
            & 'Confluence global water budget')
        call close( &
            & model%state%groundwater_routing_volume(1), &
            & 8-expected, &
            & 'Prescribed component debit')
        if (mode == series_constant) then
            call close( &
                & model%state%incoming_q_current(3), &
                & 4.0_real64, &
                & 'Independent natural tributary preserved')
            call close( &
                & model%state%outgoing_q_current(1), &
                & 1.0_real64, &
                & 'Reported boundary endpoint')
        end if
        call close( &
            & model%state%outgoing_q_current(1), &
            & model%state%outgoing_q_boundary(1,9), &
            & 'Endpoint/history agreement')
        call close( &
            & model%state%inertial_q(1), &
            & model%state%outgoing_q_current(1), &
            & 'Reported channel Q agreement')
        call close( &
            & model%state%initial_river_q(1,1), &
            & model%state%outgoing_q_current(1), &
            & 'Controlled face history')
        call close( &
            & model%exchange%catchment_q_current(1), &
            & 2.0_real64, &
            & 'Prescribed catchment local water retained')
        call check_storage_relation( &
            & model)
    end do

    call prepare( &
        & model, &
        & series_constant)
    model%boundaries%prescribed%definitions(1)%constant_value = 20
    opening = storage(model)
    call initialize_routing( &
        & model%basin, &
        & model%channels, &
        & model%coefficients, &
        & model%boundaries, &
        & model%exchange, &
        & model%state, &
        & model%diagnostics)
    call close( &
        & storage(model), &
        & opening, &
        & 'Oversized cold-start request creates no water')
    call close( &
        & model%state%outgoing_q_current(1), &
        & 2.0_real64, &
        & 'Oversized cold-start request preserves natural endpoint')
    opening = storage(model)
    call advance( &
        & model, &
        & 1)
    call close( &
        & model%diagnostics%river%requested_volume(1), &
        & 80.0_real64, &
        & 'Shortage request')
    call close( &
        & model%diagnostics%river%accepted_volume(1), &
        & 8.0_real64, &
        & 'Shortage accepts actual donor water')
    call close( &
        & model%diagnostics%river%unmet_volume(1), &
        & 72.0_real64, &
        & 'Shortage diagnostic')
    call close( &
        & model%state%outgoing_q_current(1), &
        & 2.0_real64, &
        & 'Shortage accepted endpoint')
    call close( &
        & storage(model), &
        & opening+20-outlet_volume(model), &
        & 'Shortage global budget')

    call prepare( &
        & model, &
        & series_constant)
    model%boundaries%prescribed%definitions(1)%constant_value = 0
    call advance( &
        & model, &
        & 1)
    call close( &
        & model%state%flow_velocity(1), &
        & 0.0_real64, &
        & 'Zero boundary has finite zero velocity')
    call close( &
        & model%state%groundwater_routing_volume(1), &
        & 8.0_real64, &
        & 'Zero request retains local water')

    call prepare( &
        & model, &
        & series_constant)
    model%boundaries%prescribed%definitions(1)%constant_value = tiny(1.0_real64)*1.e-12_real64
    call advance( &
        & model, &
        & 1)
    if (.not. all(ieee_is_finite(model%state%flow_velocity))) error stop 'Near-dry MC velocity is nonfinite'

    ! A knot at 0.75 s falls strictly inside the 0.5--1 s MC segment.
    call prepare( &
        & model, &
        & series_interval_mean)
    split = model
    split%settings%model_timestep = 2
    split%options%muskingum_substep_count = 4
    call advance( &
        & model, &
        & 1)
    full_volume = model%diagnostics%river%accepted_volume(1)
    call advance( &
        & split, &
        & 1)
    first_volume = split%diagnostics%river%accepted_volume(1)
    call close( &
        & first_volume, &
        & 3.25_real64, &
        & 'Mid-segment interval knot volume')
    call close( &
        & split%state%outgoing_q_current(1), &
        & 2.0_real64, &
        & 'Nodal endpoint differs from interval mean')
    call advance( &
        & split, &
        & 2)
    call close( &
        & first_volume+split%diagnostics%river%accepted_volume(1), &
        & full_volume, &
        & 'Split interval exact accepted volume')
    call close( &
        & storage(split), &
        & storage(model), &
        & 'Split outer intervals retain component budget')
    call close( &
        & split%state%outgoing_q_current(3), &
        & model%state%outgoing_q_current(3), &
        & 'Split recurrence and endpoint history')

    ! Isolate bounded loss and stored first-node history on an uncontrolled receiving reach.
    call prepare( &
        & model, &
        & series_constant)
    model%boundaries%prescribed%enabled = .false.
    opening = storage(model)
    do step = 1, 2
        model%exchange%open_water_evaporation_q(3) = 0.2_real64*step
        call advance( &
            & model, &
            & step)
        expected = 4*model%exchange%open_water_evaporation_q(3)
        call close( &
            & storage(model), &
            & opening+20-expected-outlet_volume(model), &
            & 'Two-step evaporation water budget')
        call close( &
            & model%state%initial_river_q(3,1), &
            & 5-model%exchange%open_water_evaporation_q(3), &
            & 'Stored upstream history includes actual bounded loss')
        call check_storage_relation( &
            & model)
        opening = storage(model)
    end do
    write(*,'(a)') 'MC contracts: exact knot/shortage/confluence volumes; storage identity and two-step loss balance <1e-10 m3'
contains
    subroutine check_restart( &
        & option)
        character(*), intent(in) :: option
        type(river_case) :: model
        type(river_case) :: restarted
        type(simulation_clock) :: clock
        type(io_settings) :: io
        type(atmospheric_forcing) :: weather
        type(soil_state) :: water
        type(canopy_state) :: canopy
        type(catchment_state) :: stores
        integer :: unit
        integer :: step
        integer :: catchment
        integer :: reaches
        integer :: status
        integer :: count
        character(16384) :: records(64)
        call prepare( &
            & model, &
            & series_constant)
        model%boundaries%prescribed%definitions(1)%constant_value = 0
        call advance( &
            & model, &
            & 1)
        call close( &
            & model%state%groundwater_routing_volume(1), &
            & 8.0_real64, &
            & 'Zero-release accumulated restart stock')
        model%basin%hru_count = 1
        allocate (weather%air_temperature(3))
        allocate (water%soil_water_storage(3,1))
        allocate (canopy%interception_storage(3,1))
        allocate (stores%groundwater_storage(3))
        allocate (stores%subsurface_storage(3))
        allocate (stores%surface_storage(3))
        weather%air_temperature = 20
        water%soil_water_storage = 0
        canopy%interception_storage = 0
        stores%groundwater_storage = 0
        stores%subsurface_storage = 0
        stores%surface_storage = 0
        ! Undefined inactive slots must become deterministic serialization-only zeros for MC.
        model%state%water_depth = ieee_value(1.0_real64,ieee_quiet_nan)
        model%state%water_surface_elevation = ieee_value(1.0_real64,ieee_quiet_nan)
        model%state%current_water_volume = ieee_value(1.0_real64,ieee_quiet_nan)
        model%state%previous_water_volume = ieee_value(1.0_real64,ieee_quiet_nan)
        model%state%current_flooded_area = ieee_value(1.0_real64,ieee_quiet_nan)
        model%state%stage_table_index = 1
        model%state%neighbor_q = ieee_value(1.0_real64,ieee_quiet_nan)
        clock%year = 2020
        clock%month = 1
        clock%day = 1
        io%hotstart_input_directory = './hotstart/'
        call write_hotstart( &
            & clock, &
            & io, &
            & model%basin, &
            & model%channels, &
            & weather, &
            & water, &
            & canopy, &
            & stores, &
            & model%coefficients, &
            & model%exchange, &
            & model%state)
        restarted = model
        restarted%state%groundwater_routing_volume = 0
        restarted%state%initial_river_q = 0
        restarted%exchange%catchment_q_current = 0
        if (option == 'restart_rewrite') then
            call corrupt_payload( &
                & 'hotstart/runoff_state_2020010100.bin', &
                & 'long', &
                & .false.)
            call corrupt_payload( &
                & 'hotstart/inertial_state_2020010100.bin', &
                & 'long', &
                & .true.)
            call write_hotstart( &
                & clock, &
                & io, &
                & model%basin, &
                & model%channels, &
                & weather, &
                & water, &
                & canopy, &
                & stores, &
                & model%coefficients, &
                & model%exchange, &
                & model%state)
        end if
        if (index(option, 'restart_runoff_') == 1) call corrupt_payload( &
            & 'hotstart/runoff_state_2020010100.bin', &
            & option(16:), &
            & .false.)
        if (index(option, 'restart_inertial_') == 1) call corrupt_payload( &
            & 'hotstart/inertial_state_2020010100.bin', &
            & option(18:), &
            & .true.)
        select case (trim(option))
        case ('restart_missing')
            open (newunit=unit, file='hotstart/muskingum_state_2020010100.txt', status='old')
            close (unit, status='delete')
        case ('restart_configuration')
            restarted%coefficients%muskingum_timestep(3) = 0.25
        case('restart_topology')
            restarted%basin%downstream_catchment(1) = 2
        case('restart_reaches')
            restarted%coefficients%muskingum_reach_count(3) = 2
        case('restart_malformed','restart_nonfinite','restart_trailing','restart_repetition','restart_null')
            open(newunit=unit,file='hotstart/muskingum_state_2020010100.txt',status='old')
            count = 0
            do
                read(unit,'(a)',iostat=status) records(count+1)
                if (status /= 0) exit
                count = count+1
            end do
            close(unit)
            select case(trim(option))
            case('restart_malformed')
                records(5) = '1 / 0 0 0 0'
            case('restart_nonfinite')
                records(5) = 'NaN 0 0 0 0 0'
            case('restart_trailing')
                records(5) = trim(records(5))//' 1'
            case('restart_repetition')
                records(5) = '6*0'
            case('restart_null')
                records(5) = '1,,2 0 0 0 0 0'
            end select
            open(newunit=unit,file='hotstart/muskingum_state_2020010100.txt',status='replace')
            do step = 1,count
                write(unit,'(a)') trim(records(step))
            end do
            close(unit)
        end select
        call read_hotstart( &
            & clock, &
            & io, &
            & restarted%basin, &
            & restarted%channels, &
            & weather, &
            & water, &
            & canopy, &
            & stores, &
            & restarted%coefficients, &
            & restarted%exchange, &
            & restarted%state)
        if (len_trim(option) > 0) stop 0
        if (any(restarted%state%water_depth /= 0) .or. any(restarted%state%current_water_volume /= 0)) &
            & error stop 'Inactive MC payload was not serialized as deterministic zeros'
        if (any(restarted%state%groundwater_routing_volume /= model%state%groundwater_routing_volume)) &
            & error stop 'MC restart rounded authoritative water storage'
        do catchment = 1,3
            reaches = model%coefficients%muskingum_reach_count(catchment)
            if (any(restarted%state%initial_river_q(catchment,1:reaches+1) /= &
                & model%state%initial_river_q(catchment,1:reaches+1))) error stop 'MC restart rounded routing history'
        end do
        do step = 2,3
            call advance( &
                & model, &
                & step)
            call advance( &
                & restarted, &
                & step)
            if (any(restarted%state%groundwater_routing_volume /= model%state%groundwater_routing_volume)) &
                & error stop 'MC continued restart changed component volumes'
            if (any(restarted%state%outgoing_q_current /= model%state%outgoing_q_current)) &
                & error stop 'MC continued restart changed natural receiving discharge'
        end do
        call close( &
            & model%state%groundwater_routing_volume(1), &
            & 24.0_real64, &
            & 'Continued zero-release water budget')
        open(newunit=unit,file='hotstart/muskingum_state_2020010100.txt',status='old')
        close(unit,status='delete')
        open(newunit=unit,file='hotstart/runoff_state_2020010100.bin',status='old')
        close(unit,status='delete')
        open(newunit=unit,file='hotstart/inertial_state_2020010100.bin',status='old')
        close(unit,status='delete')
    end subroutine check_restart
    subroutine corrupt_payload( &
        & path, &
        & corruption, &
        & hydraulic)
        character(*), intent(in) :: path
        character(*), intent(in) :: corruption
        logical, intent(in) :: hydraulic
        integer :: unit

        select case (trim(corruption))
        case ('short')
            open (newunit=unit, file=path, access='stream', form='unformatted', status='replace')
            write (unit) 'broken'
        case ('long')
            open (newunit=unit, file=path, access='stream', form='unformatted', status='old', position='append')
            write (unit) 'extra'
        case ('nonfinite')
            open (newunit=unit, file=path, access='stream', form='unformatted', status='old')
            if (hydraulic) then
                write (unit, pos=1) ieee_value(1._real64, ieee_quiet_nan)
            else
                write (unit, pos=1) ieee_value(1._real32, ieee_quiet_nan)
            end if
        case default
            error stop 'Unknown checkpoint corruption test'
        end select
        close (unit)
    end subroutine corrupt_payload

    subroutine check_admissible_parameters
        type(river_case) :: model
        real(real64) :: expected_k
        real(real64) :: actual_x
        real(real64) :: raw_k
        real(real64) :: dx
        real(real64) :: reference
        real(real64) :: width
        real(real64) :: slope
        real(real64) :: celerity
        real(real64) :: opening
        real(real64) :: incoming
        integer :: configuration
        integer :: step
        do configuration = 1,3
            call prepare( &
                & model, &
                & series_constant)
            model%boundaries%prescribed%enabled = .false.
            model%channels%river_length(3) = 0.001
            model%coefficients%wave_celerity(3) = 0.1
            if (configuration == 2) then
                model%channels%river_length(3) = 0.000001
                model%coefficients%wave_celerity(3) = 1
            end if
            dx = model%channels%river_length(3)*1000.0
            celerity = model%coefficients%wave_celerity(3)
            width = model%channels%river_width(3)
            slope = model%channels%river_slope(3)
            model%coefficients%reference_q(3) = 0.4_real64*width*slope*celerity*dx
            if (configuration == 3) model%coefficients%reference_q(3) = 0
            reference = model%coefficients%reference_q(3)
            actual_x = 0.5*(1-reference/(width*slope*celerity*dx))
            raw_k = dx/celerity
            expected_k = min(max(raw_k,0.5_real64/(2*(1-actual_x))),0.5_real64/(2*actual_x))
            if (configuration == 3) expected_k = 0.5_real64
            call initialize_routing( &
                & model%basin, &
                & model%channels, &
                & model%coefficients, &
                & model%boundaries, &
                & model%exchange, &
                & model%state, &
                & model%diagnostics)
            call close( &
                & storage(model)/5, &
                & expected_k, &
                & 'MC lower/upper K bound and X=0.5 initial storage')
            opening = storage(model)
            do step = 1,3
                incoming = sum(model%exchange%catchment_q_current)
                model%exchange%groundwater_q(1) = 0
                if (step == 1) model%exchange%groundwater_q(1) = 10
                incoming = 2*(incoming+sum(model%exchange%groundwater_q))
                call advance( &
                    & model, &
                    & step)
                if (any(model%state%outgoing_q_boundary < 0)) error stop 'Pulse/ramp produced negative MC Q'
                call close( &
                    & storage(model), &
                    & opening+incoming-outlet_volume(model), &
                    & 'Admissible pulse/ramp water budget')
                opening = storage(model)
            end do
        end do
    end subroutine check_admissible_parameters
    subroutine prepare( &
        & model, &
        & mode)
        type(river_case), intent(out) :: model
        integer, intent(in) :: mode
        model%options%muskingum_substep_count = 8
        call allocate_catchment_geometry( &
            & model%basin, &
            & 3, &
            & 1, &
            & 1)
        call allocate_river_geometry( &
            & model%channels, &
            & 3)
        call allocate_river_parameters( &
            & model%coefficients, &
            & 3)
        call allocate_river_state( &
            & model%state, &
            & 3, &
            & model%options%muskingum_substep_count)
        call allocate_land_river_exchange( &
            & model%exchange, &
            & 3)
        call allocate_water_diagnostics( &
            & model%diagnostics, &
            & 3, &
            & 1)
        model%settings%model_timestep = 4
        model%settings%first_subbasin = 1
        model%settings%last_subbasin = 1
        model%basin%catchment_count = 3
        model%basin%catchment_subbasin = 1
        model%basin%downstream_catchment = [3,3,-1]
        model%channels%river_width = 10
        model%channels%river_length = 0.001
        model%channels%river_slope = 0.01
        model%channels%n_manning = 0.03
        model%coefficients%routing_method = 0
        model%coefficients%routing_downstream_catchment = [3,3,-1]
        model%coefficients%muskingum_reach_count = [0,0,1]
        model%coefficients%muskingum_timestep = 0.5
        model%coefficients%wave_celerity = 1
        model%coefficients%reference_q = 1
        model%exchange%groundwater_q = [2.0_real64,3.0_real64,0.0_real64]
        model%exchange%subsurface_q = 0
        model%exchange%surface_q = 0
        model%exchange%open_water_evaporation_q = 0
        model%boundaries%prescribed%enabled = .true.
        allocate (model%boundaries%prescribed%definitions(1))
        allocate (model%boundaries%prescribed%series(1))
        model%boundaries%prescribed%definitions(1)%id = 'controlled'
        model%boundaries%prescribed%definitions(1)%catchment = 1
        model%boundaries%prescribed%definitions(1)%condition = boundary_discharge
        model%boundaries%prescribed%definitions(1)%mode = mode
        model%boundaries%prescribed%definitions(1)%constant_value = 1
        model%boundaries%prescribed%definitions(1)%series_index = 1
        model%boundaries%prescribed%series(1)%time = [0.0_real64,0.75_real64,2.25_real64,8.0_real64]
        model%boundaries%prescribed%series(1)%value = [1.0_real64,2.0_real64,0.5_real64,0.5_real64]
        call initialize_routing( &
            & model%basin, &
            & model%channels, &
            & model%coefficients, &
            & model%boundaries, &
            & model%exchange, &
            & model%state, &
            & model%diagnostics)
        call close( &
            & model%state%outgoing_q_current(1), &
            & 2.0_real64, &
            & 'Cold start retains natural outgoing Q')
        call close( &
            & model%state%incoming_q_current(3), &
            & 5.0_real64, &
            & 'Cold start retains natural confluence storage')
    end subroutine prepare
    subroutine advance( &
        & model, &
        & step)
        type(river_case), intent(inout) :: model
        integer, intent(in) :: step
        real(real64) :: before(3)
        real(real64) :: sources(3)
        real(real64) :: net(3)
        real(real64) :: after(3)
        integer :: i
        integer :: downstream
        before = model%state%groundwater_routing_volume + model%state%subsurface_routing_volume + model%state%surface_routing_volume
        sources = real(model%settings%model_timestep, real64)*0.5_real64*(model%exchange%catchment_q_current &
            & + model%exchange%groundwater_q + model%exchange%subsurface_q + model%exchange%surface_q)
        call advance_river_system( &
            & model%settings, &
            & model%basin, &
            & model%channels, &
            & model%options, &
            & model%coefficients, &
            & model%boundaries, &
            & model%exchange, &
            & model%state, &
            & model%diagnostics, &
            & step)
        if (any(model%diagnostics%river%channel_reverse_volume /= 0)) error stop 'MC accumulated reverse volume'
        net = -model%diagnostics%river%channel_forward_volume
        do i = 1, 3
            downstream = model%basin%downstream_catchment(i)
            if (downstream > 0) net(downstream) = net(downstream) + model%diagnostics%river%channel_forward_volume(i)
        end do
        after = model%state%groundwater_routing_volume + model%state%subsurface_routing_volume + model%state%surface_routing_volume
        if (all(model%exchange%open_water_evaporation_q == 0)) then
            if (any(abs(after - before - sources - net) > 1.e-10_real64)) &
                & error stop 'MC per-catchment directional-volume continuity failed'
        end if
    end subroutine advance
    real( &
        & real64) function storage(model)
        type(river_case), intent(in) :: model
        storage = sum(model%state%groundwater_routing_volume)+sum(model%state%subsurface_routing_volume) &
            & +sum(model%state%surface_routing_volume)
    end function storage
    real( &
        & real64) function outlet_volume(model)
        type(river_case), intent(in) :: model
        integer :: i
        integer :: n
        real(real64) :: dt
        dt = 0.5_real64
        n = nint(real(model%settings%model_timestep,real64)/dt)
        outlet_volume = 0
        do i = 1,n
            outlet_volume = outlet_volume+dt*0.5_real64*(model%state%outgoing_q_boundary(3,i) &
                & +model%state%outgoing_q_boundary(3,i+1))
        end do
    end function outlet_volume
    subroutine check_storage_relation( &
        & model)
        type(river_case), intent(in) :: model
        real(real64) :: k
        real(real64) :: x
        real(real64) :: volume
        x = 0.2_real64
        ! Production X uses the original default-real literal assignment.
        x = real(0.2,real64)
        k = 0.5_real64/(3.125*x**1.25)
        volume = k*(x*model%state%initial_river_q(3,1)+(1-x)*model%state%initial_river_q(3,2))
        call close( &
            & model%state%groundwater_routing_volume(3), &
            & volume, &
            & 'MC K[X*Qin+(1-X)*Qout] storage identity')
    end subroutine check_storage_relation
    subroutine close( &
        & actual, &
        & expected, &
        & message)
        real(real64), intent(in) :: actual
        real(real64), intent(in) :: expected
        character(*), intent(in) :: message
        if (abs(actual-expected) > 1.e-10_real64) then
            write(*,*) message,actual,expected
            error stop 'MC scientific contract failed'
        end if
    end subroutine close
end program muskingum_boundary_contracts
