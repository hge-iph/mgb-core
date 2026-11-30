program muskingum_boundary_contracts
    use, intrinsic :: iso_fortran_env, only: real64
    use configuration_types, only: run_settings
    use geometry_types, only: catchment_geometry, river_geometry, allocate_catchment_geometry, allocate_river_geometry
    use river_types, only: river_parameters, river_boundaries, river_state, land_river_exchange, routing_options, &
        & allocate_river_parameters, allocate_river_state, allocate_land_river_exchange, &
        & boundary_discharge, series_constant, series_instantaneous, series_interval_mean
    use diagnostics_types, only: water_diagnostics, allocate_water_diagnostics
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
    type(river_case) :: model, split
    real(real64) :: opening, expected, first_volume, full_volume, k, x, initial_profile(2)
    integer :: mode, step

    call check_admissible_parameters

    do mode = series_constant, series_interval_mean
        call prepare(model, mode)
        opening = storage(model)
        expected = boundary_integral(model%boundaries%prescribed, 1, 0.0_real64, 4.0_real64)
        call advance(model, 1)
        call close(model%diagnostics%river%requested_volume(1), expected, 'Exact requested boundary integral')
        call close(model%diagnostics%river%accepted_volume(1), expected, 'Exact accepted boundary integral')
        call close(storage(model), opening+20-outlet_volume(model), 'Confluence global water budget')
        call close(model%state%groundwater_routing_volume(1), 8-expected, 'Prescribed component debit')
        if (mode == series_constant) then
            call close(model%state%incoming_q_current(3), 4.0_real64, 'Independent natural tributary preserved')
            call close(model%state%outgoing_q_current(1), 1.0_real64, 'Reported boundary endpoint')
        end if
        call close(model%state%outgoing_q_current(1), model%state%outgoing_q_boundary(1,9), 'Endpoint/history agreement')
        call close(model%state%inertial_q(1), model%state%outgoing_q_current(1), 'Reported channel Q agreement')
        call close(model%state%initial_river_q(1,1), model%state%outgoing_q_current(1), 'Controlled face history')
        call close(model%exchange%catchment_q_current(1), 2.0_real64, 'Prescribed catchment local water retained')
        call check_storage_relation(model)
    end do

    call prepare(model, series_constant)
    model%boundaries%prescribed%definitions(1)%constant_value = 20
    opening = storage(model)
    call advance(model, 1)
    call close(model%diagnostics%river%requested_volume(1), 80.0_real64, 'Shortage request')
    call close(model%diagnostics%river%accepted_volume(1), 8.0_real64, 'Shortage accepts actual donor water')
    call close(model%diagnostics%river%unmet_volume(1), 72.0_real64, 'Shortage diagnostic')
    call close(model%state%outgoing_q_current(1), 2.0_real64, 'Shortage accepted endpoint')
    call close(storage(model), opening+20-outlet_volume(model), 'Shortage global budget')

    call prepare(model, series_constant)
    model%boundaries%prescribed%definitions(1)%constant_value = 0
    call advance(model, 1)
    call close(model%state%flow_velocity(1), 0.0_real64, 'Zero boundary has finite zero velocity')
    call close(model%state%groundwater_routing_volume(1), 8.0_real64, 'Zero request retains local water')

    ! A knot at 0.75 s falls strictly inside the 0.5--1 s MC segment.
    call prepare(model, series_interval_mean)
    split = model
    split%settings%model_timestep = 2
    call advance(model, 1)
    full_volume = model%diagnostics%river%accepted_volume(1)
    call advance(split, 1)
    first_volume = split%diagnostics%river%accepted_volume(1)
    call close(first_volume, 3.25_real64, 'Mid-segment interval knot volume')
    call close(split%state%outgoing_q_current(1), 2.0_real64, 'Nodal endpoint differs from interval mean')
    call advance(split, 2)
    call close(first_volume+split%diagnostics%river%accepted_volume(1), full_volume, 'Split interval exact accepted volume')
    call close(storage(split), storage(model), 'Split outer intervals retain component budget')
    call close(split%state%outgoing_q_current(3), model%state%outgoing_q_current(3), 'Split recurrence and endpoint history')

    ! Isolate bounded loss and stored first-node history on an uncontrolled receiving reach.
    call prepare(model, series_constant)
    model%boundaries%prescribed%enabled = .false.
    opening = storage(model)
    do step = 1, 2
        model%exchange%open_water_evaporation_q(3) = 0.2_real64*step
        call advance(model, step)
        expected = 4*model%exchange%open_water_evaporation_q(3)
        call close(storage(model), opening+20-expected-outlet_volume(model), 'Two-step evaporation water budget')
        call close(model%state%initial_river_q(3,1), 5-model%exchange%open_water_evaporation_q(3), &
            & 'Stored upstream history includes actual bounded loss')
        call check_storage_relation(model)
        opening = storage(model)
    end do
    write(*,'(a)') 'MC contracts: exact knot/shortage/confluence volumes; storage identity and two-step loss balance <1e-10 m3'
contains
    subroutine check_admissible_parameters
        type(river_case) :: model
        real(real64) :: expected_k, actual_x, raw_k, dx, reference, width, slope, celerity, opening, incoming
        integer :: configuration, step
        do configuration = 1,3
            call prepare(model,series_constant)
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
            call initialize_routing(model%basin,model%channels,model%coefficients,model%boundaries, &
                & model%exchange,model%state,model%diagnostics)
            call close(storage(model)/5,expected_k,'MC lower/upper K bound and X=0.5 initial storage')
            opening = storage(model)
            do step = 1,3
                incoming = sum(model%exchange%catchment_q_current)
                model%exchange%groundwater_q(1) = 0
                if (step == 1) model%exchange%groundwater_q(1) = 10
                incoming = 2*(incoming+sum(model%exchange%groundwater_q))
                call advance(model,step)
                if (any(model%state%outgoing_q_boundary < 0)) error stop 'Pulse/ramp produced negative MC Q'
                call close(storage(model),opening+incoming-outlet_volume(model),'Admissible pulse/ramp water budget')
                opening = storage(model)
            end do
        end do
    end subroutine check_admissible_parameters
    subroutine prepare(model, mode)
        type(river_case), intent(out) :: model
        integer, intent(in) :: mode
        call allocate_catchment_geometry(model%basin,3,1,1)
        call allocate_river_geometry(model%channels,3)
        call allocate_river_parameters(model%coefficients,3)
        call allocate_river_state(model%state,3)
        call allocate_land_river_exchange(model%exchange,3)
        call allocate_water_diagnostics(model%diagnostics,3,1)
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
        allocate(model%boundaries%prescribed%definitions(1),model%boundaries%prescribed%series(1))
        model%boundaries%prescribed%definitions(1)%id = 'controlled'
        model%boundaries%prescribed%definitions(1)%catchment = 1
        model%boundaries%prescribed%definitions(1)%condition = boundary_discharge
        model%boundaries%prescribed%definitions(1)%mode = mode
        model%boundaries%prescribed%definitions(1)%constant_value = 1
        model%boundaries%prescribed%definitions(1)%series_index = 1
        model%boundaries%prescribed%series(1)%time = [0.0_real64,0.75_real64,2.25_real64,8.0_real64]
        model%boundaries%prescribed%series(1)%value = [1.0_real64,2.0_real64,0.5_real64,0.5_real64]
        call initialize_routing(model%basin,model%channels,model%coefficients,model%boundaries, &
            & model%exchange,model%state,model%diagnostics)
        call close(model%state%outgoing_q_current(1),2.0_real64,'Cold start retains natural outgoing Q')
        call close(model%state%incoming_q_current(3),5.0_real64,'Cold start retains natural confluence storage')
    end subroutine prepare
    subroutine advance(model, step)
        type(river_case), intent(inout) :: model
        integer, intent(in) :: step
        call advance_river_system(model%settings,model%basin,model%channels,model%options,model%coefficients, &
            & model%boundaries,model%exchange,model%state,model%diagnostics,step)
    end subroutine advance
    real(real64) function storage(model)
        type(river_case), intent(in) :: model
        storage = sum(model%state%groundwater_routing_volume)+sum(model%state%subsurface_routing_volume) &
            & +sum(model%state%surface_routing_volume)
    end function storage
    real(real64) function outlet_volume(model)
        type(river_case), intent(in) :: model
        integer :: i, n
        real(real64) :: dt
        dt = 0.5_real64
        n = nint(real(model%settings%model_timestep,real64)/dt)
        outlet_volume = 0
        do i = 1,n
            outlet_volume = outlet_volume+dt*0.5_real64*(model%state%outgoing_q_boundary(3,i) &
                & +model%state%outgoing_q_boundary(3,i+1))
        end do
    end function outlet_volume
    subroutine check_storage_relation(model)
        type(river_case), intent(in) :: model
        real(real64) :: k, x, volume
        x = 0.2_real64
        ! Production X uses the original default-real literal assignment.
        x = real(0.2,real64)
        k = 0.5_real64/(3.125*x**1.25)
        volume = k*(x*model%state%initial_river_q(3,1)+(1-x)*model%state%initial_river_q(3,2))
        call close(model%state%groundwater_routing_volume(3),volume,'MC K[X*Qin+(1-X)*Qout] storage identity')
    end subroutine check_storage_relation
    subroutine close(actual, expected, message)
        real(real64), intent(in) :: actual, expected
        character(*), intent(in) :: message
        if (abs(actual-expected) > 1.e-10_real64) then
            write(*,*) message,actual,expected
            error stop 'MC scientific contract failed'
        end if
    end subroutine close
end program muskingum_boundary_contracts
