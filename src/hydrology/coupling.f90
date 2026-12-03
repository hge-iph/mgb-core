module coupling

    use, intrinsic :: iso_fortran_env, only: int32, real32
    implicit none
    private
    public :: advance_hydrology

contains

    subroutine advance_hydrology( &
        & i_step)
        use config, only: inertial_catchment_count
        use catchment, only: update_catchment
        use channel_routing, only: advance_routing
        use state, only: &
            & previous_outer_discharge, &
            & inertial_q
        integer(int32), intent(in) :: i_step

        call update_catchment
        call advance_routing( &
            & i_step)
        if (inertial_catchment_count > 0) previous_outer_discharge = real(inertial_q, real32)
    end subroutine advance_hydrology

end module coupling
