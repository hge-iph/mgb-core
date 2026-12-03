module channel_routing

    use, intrinsic :: iso_fortran_env, only: int32
    implicit none
    private
    public :: prepare_routing, initialize_routing, advance_routing

contains

    subroutine advance_routing( &
        & i_step)
        use river_muskingum, only: route_muskingum_cunge_network
        use river_inertial, only: route_inertial_flow
        use config, only: &
            & routing_method, &
            & inertial_catchment_count, &
            & catchment_count
        use state, only: &
            & catchment_q_current, &
            & groundwater_q, &
            & subsurface_q, &
            & surface_q
        integer(int32), intent(in) :: i_step
        integer(int32) :: i_catch

        ! Muskingum shifts the previous lateral boundary before the common sum.
        if (routing_method(1) == 0) then
            call route_muskingum_cunge_network( &
                & i_step)
        end if

        ! Calculates lateral inflow
        do i_catch = 1, catchment_count
            catchment_q_current(i_catch) = groundwater_q(i_catch) + subsurface_q(i_catch) + surface_q(i_catch)
            !sums surface, subsurface and
        end do

        if (inertial_catchment_count > 0) then
            call route_inertial_flow( &
                & i_step)
        end if
    end subroutine advance_routing


    subroutine prepare_routing
        use config, only: inertial_catchment_count
        use river_muskingum, only: calculate_muskingum_cunge_parameters
        use river_inertial, only: prepare_inertial_routing

        ! Both methods use the Muskingum reference discharge at startup.
        call calculate_muskingum_cunge_parameters
        if (inertial_catchment_count > 0) call prepare_inertial_routing
    end subroutine prepare_routing

    subroutine initialize_routing
        use config, only: inertial_catchment_count
        use river_muskingum, only: initialize_muskingum_cunge_routing
        use river_inertial, only: initialize_inertial_routing

        call initialize_muskingum_cunge_routing
        if (inertial_catchment_count > 0) call initialize_inertial_routing
    end subroutine initialize_routing

end module channel_routing
