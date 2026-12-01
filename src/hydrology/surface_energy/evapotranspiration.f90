module surface_energy_evapotranspiration

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    use land_types, only: &
        & evapotranspiration_inputs, &
        & radiation_fluxes, &
        & evapotranspiration_memory, &
        & evapotranspiration_context, &
        & penman_monteith_method
    use surface_energy_penman_monteith, only: &
        & prepare_penman_monteith, &
        & finish_penman_monteith
    implicit none
    private
    public :: prepare_evapotranspiration
    public :: compute_soil_et

contains

    function prepare_evapotranspiration( &
        & method, &
        & inputs, &
        & radiation, &
        & timestep, &
        & memory, &
        & unrestricted_fraction) result(context)
        integer(int32), intent(in) :: method
        type(evapotranspiration_inputs), intent(in) :: inputs
        type(radiation_fluxes), intent(in) :: radiation
        real(real32), intent(in) :: timestep
        type(evapotranspiration_memory), intent(in) :: memory
        real(real32), intent(in) :: unrestricted_fraction
        type(evapotranspiration_context) :: context
        select case (method)
        case (penman_monteith_method)
            context = prepare_penman_monteith(inputs, radiation, timestep, memory, unrestricted_fraction)
        case default
            error stop 'Unknown evapotranspiration method'
        end select
    end function prepare_evapotranspiration

    function compute_soil_et( &
        & method, &
        & context, &
        & remaining_energy_fraction) result(et)
        integer(int32), intent(in) :: method
        type(evapotranspiration_context), intent(in) :: context
        real(real64), intent(in) :: remaining_energy_fraction
        real(real64) :: et
        select case (method)
        case (penman_monteith_method)
            et = finish_penman_monteith(context, remaining_energy_fraction)
        case default
            error stop 'Unknown evapotranspiration method'
        end select
    end function compute_soil_et

end module surface_energy_evapotranspiration
