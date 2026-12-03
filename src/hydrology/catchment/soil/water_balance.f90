module soil_water_balance

    use, intrinsic :: iso_fortran_env, only: int32, real64
    implicit none
    private
    public :: update_soil_water_balance

contains

    subroutine update_soil_water_balance( &
        & i_catch, &
        & i_sub, &
        & i_hru, &
        & p, &
        & et_soil, &
        & d_sup, &
        & d_int, &
        & d_bas, &
        & cap, &
        & d_infil)
        use soil_single_layer, only: solve_single_layer
        use config, only: &
            & single_layer_method, &
            & soil_method, &
            & model_timestep, &
            & routing_method, &
            & subsurface_drainage_timescale
        use attributes, only: catchment_area
        use state, only: &
            & soil_water_storage, &
            & current_flooded_area
        use parameters, only: &
            & max_capillary_flux, &
            & b_arno, &
            & subsurface_conductivity, &
            & groundwater_conductivity, &
            & lambda_brooks_corey, &
            & capillary_threshold_fraction, &
            & floodplain_infiltration_rate, &
            & max_soil_water_storage
        integer(int32), intent(in) :: i_catch
        integer(int32), intent(in) :: i_sub
        integer(int32), intent(in) :: i_hru
        real(real64), intent(in) :: p
        real(real64), intent(inout) :: et_soil
        real(real64), intent(out) :: d_sup
        real(real64), intent(out) :: d_int
        real(real64), intent(out) :: d_bas
        real(real64), intent(out) :: cap
        real(real64), intent(out) :: d_infil

        cap = max_capillary_flux(i_sub, i_hru)
        select case (soil_method)
        case (single_layer_method)
            call solve_single_layer( &
                & p, &
                & et_soil, &
                & soil_water_storage(i_catch, i_hru), &
                & real(max_soil_water_storage(i_sub, i_hru), real64), &
                & real(b_arno(i_sub, i_hru), real64), &
                & real(subsurface_conductivity(i_sub, i_hru), real64), &
                & real(groundwater_conductivity(i_sub, i_hru), real64), &
                & real(lambda_brooks_corey(i_sub, i_hru), real64), &
                & d_sup, &
                & d_int, &
                & d_bas, &
                & cap, &
                & real(capillary_threshold_fraction(i_sub, i_hru), real64), &
                & d_infil, &
                & model_timestep, &
                & routing_method(i_catch) /= 0, &
                & real(catchment_area(i_catch), real64), &
                & real(floodplain_infiltration_rate(i_sub, i_hru), real64), &
                & current_flooded_area(i_catch), &
                & subsurface_drainage_timescale)
        case default
            error stop 'Unknown soil_method'
        end select
    end subroutine update_soil_water_balance

end module soil_water_balance
