module runoff_routing

    use, intrinsic :: iso_fortran_env, only: int32, real64
    implicit none
    private
    public :: route_catchment_runoff

contains

    subroutine route_catchment_runoff( &
        & i_catch, &
        & i_sub, &
        & q_cap_acc)
        use linear_stores, only: release_linear_stores
        use config, only: &
            & routing_method, &
            & model_timestep
        use parameters, only: &
            & groundwater_routing_coefficient, &
            & subsurface_routing_coefficient, &
            & surface_routing_coefficient, &
            & time_of_concentration
        use state, only: &
            & groundwater_storage, &
            & subsurface_storage, &
            & surface_storage, &
            & groundwater_q, &
            & subsurface_q, &
            & surface_q
        integer(int32), intent(in) :: i_catch
        integer(int32), intent(in) :: i_sub
        real(real64), intent(in) :: q_cap_acc
        real(real64) :: tk_bas
        real(real64) :: tk_int
        real(real64) :: tk_sup

        tk_bas = groundwater_routing_coefficient(i_sub)*3600.
        tk_int = subsurface_routing_coefficient(i_sub)*time_of_concentration(i_catch)
        tk_sup = surface_routing_coefficient(i_sub)*time_of_concentration(i_catch)
        call release_linear_stores( &
            & routing_method(i_catch), &
            & model_timestep, &
            & q_cap_acc, &
            & tk_bas, &
            & tk_int, &
            & tk_sup, &
            & groundwater_storage(i_catch), &
            & subsurface_storage(i_catch), &
            & surface_storage(i_catch), &
            & groundwater_q(i_catch), &
            & subsurface_q(i_catch), &
            & surface_q(i_catch))
    end subroutine route_catchment_runoff

end module runoff_routing
