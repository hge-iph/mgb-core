module soil_water_balance

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    use land_types, only: &
        & soil_hru_parameters, &
        & soil_inputs, &
        & soil_solution, &
        & single_layer_method
    use soil_single_layer, only: &
        & solve_single_layer
    implicit none
    private
    public :: solve_soil

contains

    function solve_soil( &
        & method, &
        & initial_water, &
        & coefficients, &
        & inputs, &
        & drainage_timescale) result(solution)
        integer(int32), intent(in) :: method
        real(real64), intent(in) :: initial_water
        type(soil_hru_parameters), intent(in) :: coefficients
        type(soil_inputs), intent(in) :: inputs
        real(real32), intent(in) :: drainage_timescale
        type(soil_solution) :: solution
        select case (method)
        case (single_layer_method)
            solution = solve_single_layer(initial_water, coefficients, inputs, drainage_timescale)
        case default
            error stop 'Unknown soil method'
        end select
    end function solve_soil

end module soil_water_balance
