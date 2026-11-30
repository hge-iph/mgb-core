program river_extensions_contracts

    use, intrinsic :: iso_fortran_env, only: &
        & real32, &
        & real64
    use, intrinsic :: ieee_arithmetic, only: &
        & ieee_is_finite
    use configuration_types, only: &
        & run_settings
    use geometry_types, only: &
        & catchment_geometry, &
        & river_geometry, &
        & allocate_catchment_geometry, &
        & allocate_river_geometry
    use river_types, only: &
        & routing_options, &
        & river_parameters, &
        & river_boundaries, &
        & land_river_exchange, &
        & river_state, &
        & allocate_river_parameters, &
        & allocate_land_river_exchange, &
        & allocate_river_state
    use river_types, only: &
        & river_boundary_conditions, &
        & allocate_boundary_conditions, &
        & boundary_discharge, &
        & boundary_stage, &
        & series_constant, &
        & connection_open
    use diagnostics_types, only: &
        & water_diagnostics, &
        & allocate_water_diagnostics
    use river_channel_routing, only: &
        & accept_routing_transfers, &
        & advance_hydraulic_discharge, &
        & advance_hydraulic_continuity
    use river_step, only: &
        & advance_river_system
    use connection_io, only: &
        & write_connection_state, &
        & read_connection_state
    implicit none

    type :: river_case
        type(run_settings) :: settings
        type(catchment_geometry) :: basin
        type(river_geometry) :: channels
        type(routing_options) :: options
        type(river_parameters) :: coefficients
        type(river_boundaries) :: boundaries
        type(land_river_exchange) :: exchange
        type(river_state) :: hydraulics
        type(water_diagnostics) :: diagnostics
        type(river_boundary_conditions) :: conditions
    end type river_case

    character(32) :: option
    type(river_case) :: failing
    call get_command_argument(1,option)
    if (option == 'vertical_deficit') then
        call prepare_case( &
            & failing, &
            & 1)
        failing%hydraulics%previous_water_volume = 1
        failing%exchange%potential_open_water_et = 2
        call advance_case( &
            & failing, &
            & 1)
        stop 0
    end if
    call check_no_feature_shortage
    call check_inactive_budget
    call check_no_circular_credit
    call check_joint_donor_budget
    call check_reverse_donor
    call check_zero_wind_identity
    call check_closed_exchange_restart
    call check_combined_conditions
    call check_negative_outlet_geometry
    call check_dry_channel_velocity

contains

    subroutine check_no_feature_shortage
        type(river_case) :: model
        call prepare_case( &
            & model, &
            & 1)
        model%options%downstream_water_surface_slope = 0.01_real64
        model%hydraulics%water_depth = 10
        model%hydraulics%water_surface_elevation = 10
        model%hydraulics%previous_water_volume = 1
        model%hydraulics%current_water_volume = 1
        call advance_case( &
            & model, &
            & 1)
        if (abs(model%hydraulics%inertial_q(1)-1.0_real64) > 1.e-12_real64) &
            & error stop 'Unconfigured inertial flow bypassed donor acceptance'
        if (abs(model%hydraulics%current_water_volume(1)) > 1.e-12_real64) &
            & error stop 'Unconfigured inertial continuity lost water'
    end subroutine check_no_feature_shortage

    subroutine check_inactive_budget
        type(river_case) :: model
        call prepare_case( &
            & model, &
            & 2)
        model%basin%catchment_subbasin(2) = 2
        model%hydraulics%previous_water_volume(2) = 1
        model%hydraulics%current_water_volume(2) = 1
        model%exchange%potential_open_water_et(2) = 1000000
        call advance_case( &
            & model, &
            & 1)
        if (model%hydraulics%current_water_volume(2) /= 1) error stop 'Inactive budget was advanced'
    end subroutine check_inactive_budget

    subroutine check_no_circular_credit
        type(river_case) :: model
        call prepare_case( &
            & model, &
            & 2)
        model%coefficients%routing_downstream_catchment(1) = 2
        model%hydraulics%previous_water_volume = [10.0_real64,0.0_real64]
        model%hydraulics%inertial_q = [10.0_real64,10.0_real64]
        call accept_routing_transfers(model%settings,model%basin,model%coefficients,model%exchange, &
            & model%hydraulics,model%boundaries,model%diagnostics%river,1.0_real64)
        if (model%hydraulics%inertial_q(1) /= 10 .or. model%hydraulics%inertial_q(2) /= 0) &
            & error stop 'Same-substep incoming transfer credited a donor'
    end subroutine check_no_circular_credit

    subroutine prepare_case( &
        & model, &
        & catchment_count)
        type(river_case), intent(out) :: model
        integer, intent(in) :: catchment_count
        integer :: i_catch

        call allocate_catchment_geometry( &
            & model%basin, &
            & catchment_count, &
            & 1, &
            & 1)
        call allocate_river_geometry( &
            & model%channels, &
            & catchment_count)
        call allocate_river_parameters( &
            & model%coefficients, &
            & catchment_count)
        call allocate_land_river_exchange( &
            & model%exchange, &
            & catchment_count)
        call allocate_river_state( &
            & model%hydraulics, &
            & catchment_count)
        call allocate_water_diagnostics( &
            & model%diagnostics, &
            & catchment_count, &
            & 1)
        model%settings%first_subbasin = 1
        model%settings%last_subbasin = 1
        model%settings%model_timestep = 1
        call allocate_boundary_conditions( &
            & model%conditions, &
            & catchment_count)
        model%basin%catchment_count = catchment_count
        model%basin%catchment_subbasin = 1
        model%basin%catchment_area = 10
        model%channels%river_width = 10
        model%channels%river_length = 1
        model%channels%n_manning = 0.03
        model%channels%bankfull_depth = 1
        model%channels%floodplain_point_count = 1
        model%options%thread_count = 1
        model%options%courant_alpha = 0.02
        model%coefficients%inertial_catchment_count = catchment_count
        model%coefficients%routing_method = 1
        model%coefficients%routing_downstream_catchment = -1
        model%coefficients%upstream_topology = 0
        do i_catch = 1, catchment_count
            model%coefficients%stage_table(1:3, i_catch) = [0._real64, 1._real64, 2._real64]
            model%coefficients%volume_table(1:3, i_catch) = [0._real64, 100._real64, 200._real64]
            model%coefficients%area_table(1:3, i_catch) = 0.01_real64
        end do
        model%hydraulics%water_surface_elevation = 1
        model%hydraulics%water_depth = 1
        model%hydraulics%inertial_q = 0
        model%hydraulics%outgoing_q_current = 0
        model%hydraulics%flow_velocity = 0
        model%hydraulics%previous_water_volume = 100
        model%hydraulics%current_water_volume = 100
        model%hydraulics%current_flooded_area = 0.01_real64
        model%hydraulics%neighbor_q = 0
        model%hydraulics%stage_table_index = 1
        model%exchange%groundwater_q = 0
        model%exchange%subsurface_q = 0
        model%exchange%surface_q = 0
        model%exchange%catchment_q_current = 0
        model%exchange%throughfall = 0
        model%exchange%potential_open_water_et = 0
        model%exchange%floodplain_infiltration = 0
        model%diagnostics%total_water_storage = 0
        model%diagnostics%et%total = 0
        model%diagnostics%et%open_water = 0
    end subroutine prepare_case

    subroutine prepare_connections( &
        & model, &
        & from_catchment, &
        & to_catchment)
        type(river_case), intent(inout) :: model
        integer, intent(in) :: from_catchment(:)
        integer, intent(in) :: to_catchment(:)
        integer :: count
        integer :: index

        count = size(from_catchment)
        model%coefficients%connections%count = count
        allocate (model%coefficients%connections%connection_id(count))
        allocate (model%coefficients%connections%from_catchment(count))
        allocate (model%coefficients%connections%to_catchment(count))
        allocate (model%coefficients%connections%mode(count))
        allocate (model%coefficients%connections%width(count))
        allocate (model%coefficients%connections%distance(count))
        allocate (model%coefficients%connections%manning_n(count))
        allocate (model%coefficients%connections%sill_elevation(count))
        allocate (model%hydraulics%connections%discharge(count))
        do index = 1, count
            write (model%coefficients%connections%connection_id(index), '(a,i0)') 'link_', index
        end do
        model%coefficients%connections%from_catchment = from_catchment
        model%coefficients%connections%to_catchment = to_catchment
        model%coefficients%connections%mode = connection_open
        model%coefficients%connections%width = 2
        model%coefficients%connections%distance = 20
        model%coefficients%connections%manning_n = 0.03
        model%coefficients%connections%sill_elevation = 0
        model%hydraulics%connections%discharge = 0
        model%options%lateral_connections_enabled = 1
    end subroutine prepare_connections

    subroutine prepare_boundaries( &
        & model)
        type(river_case), intent(inout) :: model
        integer :: count
        integer :: index

        count = model%basin%catchment_count
        model%options%boundaries_enabled = 1
        model%boundaries%prescribed%enabled = .true.
        allocate (model%boundaries%prescribed%definitions(count))
        allocate (model%boundaries%prescribed%series(0))
        allocate (model%diagnostics%river%requested_volume(count))
        allocate (model%diagnostics%river%accepted_volume(count))
        allocate (model%diagnostics%river%unmet_volume(count))
        do index = 1, count
            write (model%boundaries%prescribed%definitions(index)%id, '(a,i0)') 'outlet_', index
            model%boundaries%prescribed%definitions(index)%catchment = index
            model%boundaries%prescribed%definitions(index)%condition = boundary_discharge
            model%boundaries%prescribed%definitions(index)%mode = series_constant
        end do
    end subroutine prepare_boundaries

    subroutine check_joint_donor_budget
        type(river_case) :: model
        integer :: from_catchment(2)
        integer :: to_catchment(2)

        from_catchment = [1, 1]
        to_catchment = [2, 3]

        call prepare_case( &
            & model, &
            & 3)
        call prepare_connections( &
            & model, &
            & from_catchment, &
            & to_catchment)
        model%coefficients%routing_downstream_catchment(1) = 2
        model%coefficients%upstream_topology(2, 1:2) = [1, 1]
        model%hydraulics%previous_water_volume = [10._real64, 100._real64, 100._real64]
        model%hydraulics%inertial_q = [8._real64, 0._real64, 0._real64]
        model%hydraulics%connections%discharge = 6
        call accept_routing_transfers( &
            & model%settings, &
            & model%basin, &
            & model%coefficients, &
            & model%exchange, &
            & model%hydraulics, &
            & model%boundaries, &
            & model%diagnostics%river, &
            & 1._real64)
        if (model%hydraulics%inertial_q(1) /= 4) error stop 'Channel did not share donor budget'
        if (any(model%hydraulics%connections%discharge /= 3)) error stop 'Faces did not share donor budget'
        call advance_hydraulic_continuity( &
            & model%settings, &
            & model%basin, &
            & model%channels, &
            & model%options, &
            & model%coefficients, &
            & model%exchange, &
            & model%hydraulics, &
            & model%diagnostics, &
            & 1._real64, &
            & 1._real64, &
            & 1._real64)
        if (any(abs(model%hydraulics%current_water_volume - [0._real64, 107._real64, 103._real64]) > 1.e-12_real64)) &
            & error stop 'Accepted transfers did not enter both balances'
    end subroutine check_joint_donor_budget

    subroutine check_reverse_donor
        type(river_case) :: model

        call prepare_case( &
            & model, &
            & 2)
        model%coefficients%routing_downstream_catchment(1) = 2
        model%coefficients%upstream_topology(2, 1:2) = [1, 1]
        model%hydraulics%previous_water_volume = [100._real64, 10._real64]
        model%hydraulics%inertial_q = [-100._real64, 0._real64]
        call accept_routing_transfers( &
            & model%settings, &
            & model%basin, &
            & model%coefficients, &
            & model%exchange, &
            & model%hydraulics, &
            & model%boundaries, &
            & model%diagnostics%river, &
            & 1._real64)
        if (model%hydraulics%inertial_q(1) /= -10) error stop 'Reverse flow used the wrong donor'
    end subroutine check_reverse_donor

    subroutine check_zero_wind_identity
        type(river_case) :: original
        type(river_case) :: zero_stress

        call prepare_case( &
            & original, &
            & 1)
        ! Both runs use the same donor-constrained algorithm at low storage.
        original%settings%model_timestep = 10
        original%hydraulics%previous_water_volume = 1
        original%hydraulics%current_water_volume = 1
        original%hydraulics%inertial_q = 8
        original%hydraulics%neighbor_q = 99
        zero_stress = original
        zero_stress%options%wind_stress_enabled = 1
        zero_stress%coefficients%wind%enabled = .true.
        allocate (zero_stress%coefficients%wind%azimuth(1))
        allocate (zero_stress%coefficients%wind%stress_coefficient(1))
        allocate (zero_stress%coefficients%wind%direction_series_index(1))
        allocate (zero_stress%coefficients%wind%direction_series(0))
        zero_stress%coefficients%wind%stress_coefficient = 0
        call advance_river_system( &
            & original%settings, &
            & original%basin, &
            & original%channels, &
            & original%options, &
            & original%coefficients, &
            & original%boundaries, &
            & original%exchange, &
            & original%hydraulics, &
            & original%diagnostics, &
            & 1)
        call advance_river_system( &
            & zero_stress%settings, &
            & zero_stress%basin, &
            & zero_stress%channels, &
            & zero_stress%options, &
            & zero_stress%coefficients, &
            & zero_stress%boundaries, &
            & zero_stress%exchange, &
            & zero_stress%hydraulics, &
            & zero_stress%diagnostics, &
            & 1, &
            & [0._real32])
        if (any(original%hydraulics%inertial_q /= zero_stress%hydraulics%inertial_q)) error stop 'Zero wind changed Q'
        if (any(original%hydraulics%current_water_volume /= zero_stress%hydraulics%current_water_volume)) &
            & error stop 'Zero wind changed storage'
        if (any(original%hydraulics%neighbor_q /= 0)) error stop 'Disabled connections retained restart flux'
    end subroutine check_zero_wind_identity

    subroutine check_closed_exchange_restart
        type(river_case) :: model
        type(river_case) :: restarted
        integer :: i_step
        integer :: input_unit

        call prepare_case( &
            & model, &
            & 2)
        call prepare_connections( &
            & model, &
            & [1], &
            & [2])
        call prepare_boundaries( &
            & model)
        model%settings%model_timestep = 4
        model%hydraulics%previous_water_volume(1) = 110
        model%hydraulics%current_water_volume(1) = 110
        model%hydraulics%water_surface_elevation(1) = 1.1
        model%hydraulics%water_depth(1) = 1.1
        call advance_case( &
            & model, &
            & 1)
        if (model%hydraulics%connections%discharge(1) <= 0) error stop 'Open connection did not carry water'
        if (abs(sum(model%hydraulics%current_water_volume) - 210._real64) > 1.e-10_real64) error stop 'Exchange lost water'
        call write_connection_state( &
            & './', &
            & 'coordinator_contract', &
            & model%coefficients%connections, &
            & model%hydraulics%connections)
        restarted = model
        restarted%hydraulics%connections%discharge = 0
        call read_connection_state( &
            & './', &
            & 'coordinator_contract', &
            & restarted%coefficients%connections, &
            & restarted%hydraulics%connections)
        do i_step = 2, 3
            call advance_case( &
                & model, &
                & i_step)
            call advance_case( &
                & restarted, &
                & i_step)
        end do
        if (any(model%hydraulics%current_water_volume /= restarted%hydraulics%current_water_volume)) &
            & error stop 'Connection restart changed continued storage'
        if (any(model%hydraulics%connections%discharge /= restarted%hydraulics%connections%discharge)) &
            & error stop 'Connection restart changed discharge history'
        open (newunit=input_unit, file='connection_state_coordinator_contract.txt', status='old')
        close (input_unit, status='delete')
    end subroutine check_closed_exchange_restart

    subroutine check_combined_conditions
        type(river_case) :: model
        type(river_case) :: no_wind
        real(real64) :: expected

        call prepare_case( &
            & model, &
            & 2)
        call prepare_connections( &
            & model, &
            & [1], &
            & [2])
        call prepare_boundaries( &
            & model)
        model%settings%model_timestep = 4
        model%coefficients%routing_downstream_catchment(1) = 2
        model%coefficients%upstream_topology(2, 1:2) = [1, 1]
        model%boundaries%prescribed%definitions(1)%constant_value = 4
        model%boundaries%prescribed%definitions(2)%condition = boundary_stage
        model%boundaries%prescribed%definitions(2)%constant_value = 1
        model%options%wind_stress_enabled = 1
        model%coefficients%wind%enabled = .true.
        allocate (model%coefficients%wind%azimuth(2))
        allocate (model%coefficients%wind%stress_coefficient(2))
        allocate (model%coefficients%wind%direction_series_index(2))
        allocate (model%coefficients%wind%direction_series(1))
        allocate (model%coefficients%wind%direction_series(1)%time(2))
        allocate (model%coefficients%wind%direction_series(1)%value(2))
        model%coefficients%wind%azimuth = 0
        model%coefficients%wind%stress_coefficient = [0._real64, 2.e-5_real64]
        model%coefficients%wind%direction_series_index = [0, 1]
        model%coefficients%wind%direction_series(1)%time = [0._real64, 12._real64]
        model%coefficients%wind%direction_series(1)%value = 180
        no_wind = model
        no_wind%options%wind_stress_enabled = 0
        no_wind%coefficients%wind%enabled = .false.
        call advance_case( &
            & model, &
            & 1)
        call advance_case( &
            & no_wind, &
            & 1)
        expected = 200 - model%diagnostics%river%accepted_volume(2)
        if (abs(sum(model%hydraulics%current_water_volume) - expected) > 1.e-10_real64) &
            & error stop 'Combined external and internal transfers do not close'
        if (abs(model%diagnostics%river%accepted_volume(1) - 16._real64) > 1.e-10_real64) &
            & error stop 'Combined prescribed transfer was lost'
        if (model%hydraulics%inertial_q(2) == no_wind%hydraulics%inertial_q(2)) error stop 'Wind never reached solver'
        if (.not. all(ieee_is_finite(model%hydraulics%current_water_volume))) error stop 'Nonfinite combined state'
    end subroutine check_combined_conditions

    subroutine check_negative_outlet_geometry
        type(river_case) :: ordinary
        type(river_case) :: former_dam
        integer :: boundary_case

        ! Issue #19: every negative outlet index uses the current reach geometry.
        do boundary_case = 1, 2
            call prepare_case( &
                & ordinary, &
                & 1)
            ordinary%channels%river_width = 17
            ordinary%channels%river_length = 2
            ordinary%hydraulics%inertial_q = 1
            if (boundary_case == 2) ordinary%options%downstream_water_surface_slope = 0.1_real64
            former_dam = ordinary
            former_dam%coefficients%routing_downstream_catchment = -2
            call advance_discharge_phase( &
                & ordinary)
            call advance_discharge_phase( &
                & former_dam)
            if (.not. all(ieee_is_finite(former_dam%hydraulics%inertial_q))) error stop 'Nonfinite negative-outlet discharge'
            if (.not. all(ieee_is_finite(former_dam%hydraulics%flow_velocity))) error stop 'Nonfinite negative-outlet velocity'
            if (former_dam%hydraulics%inertial_q(1) <= 0) error stop 'Negative-outlet case did not route water'
            if (any(former_dam%hydraulics%inertial_q /= ordinary%hydraulics%inertial_q)) &
                & error stop 'Negative outlet used different reach geometry'
        end do
    end subroutine check_negative_outlet_geometry

    subroutine check_dry_channel_velocity
        type(river_case) :: model

        ! Issue #20: both sides of the outlet are at bed level, so flow depth is exactly zero.
        call prepare_case( &
            & model, &
            & 1)
        model%channels%bankfull_depth = 0
        model%hydraulics%water_depth = 0
        model%hydraulics%water_surface_elevation = 0
        model%hydraulics%previous_water_volume = 0
        model%hydraulics%current_water_volume = 0
        model%hydraulics%inertial_q = 7
        call advance_discharge_phase( &
            & model)
        if (.not. all(ieee_is_finite(model%hydraulics%flow_velocity))) error stop 'Dry channel produced nonfinite velocity'
        if (any(model%hydraulics%inertial_q /= 0)) error stop 'Dry channel retained momentum discharge'
        if (any(model%hydraulics%flow_velocity /= 0)) error stop 'Dry channel retained velocity'
        call advance_case( &
            & model, &
            & 1)
        if (.not. all(ieee_is_finite(model%hydraulics%current_water_volume))) error stop 'Dry routing produced nonfinite volume'
        if (.not. all(ieee_is_finite(model%hydraulics%water_depth))) error stop 'Dry routing produced nonfinite depth'
        if (.not. all(ieee_is_finite(model%hydraulics%flow_velocity))) error stop 'Dry routing produced nonfinite velocity'

        ! A prescribed candidate can be nonzero at zero depth before donor acceptance.
        model%hydraulics%water_depth = 0
        model%hydraulics%water_surface_elevation = 0
        model%conditions%discharge_active = .true.
        model%conditions%discharge = 2
        call advance_discharge_phase( &
            & model)
        if (any(model%hydraulics%inertial_q /= 2)) error stop 'Dry prescribed candidate was not applied'
        if (.not. all(ieee_is_finite(model%hydraulics%flow_velocity))) error stop 'Dry prescribed flow produced nonfinite velocity'
        if (any(model%hydraulics%flow_velocity /= 0)) error stop 'Dry prescribed flow retained velocity'
    end subroutine check_dry_channel_velocity

    subroutine advance_discharge_phase( &
        & model)
        type(river_case), intent(inout) :: model

        call advance_hydraulic_discharge( &
            & model%settings, &
            & model%basin, &
            & model%channels, &
            & model%options, &
            & model%coefficients, &
            & model%hydraulics, &
            & model%conditions, &
            & 1._real64)
    end subroutine advance_discharge_phase

    subroutine advance_case( &
        & model, &
        & i_step)
        type(river_case), intent(inout) :: model
        integer, intent(in) :: i_step
        real(real32) :: wind_speed(2)

        wind_speed = 4
        call advance_river_system( &
            & model%settings, &
            & model%basin, &
            & model%channels, &
            & model%options, &
            & model%coefficients, &
            & model%boundaries, &
            & model%exchange, &
            & model%hydraulics, &
            & model%diagnostics, &
            & i_step, &
            & wind_speed)
    end subroutine advance_case

end program river_extensions_contracts
