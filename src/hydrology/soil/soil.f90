module soil

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    use land_types, only: &
        & soil_hru_parameters, &
        & soil_inputs, &
        & soil_solution, &
        & mgb_soil_method
    use mgb_soil, only: &
        & solve_mgb_soil
    implicit none
    private
    public :: solve_soil

contains

    function solve_soil( &
        & method, &
        & initial_water, &
        & coefficients, &
        & inputs) result(solution)
        integer(int32), intent(in) :: method
        real(real64), intent(in) :: initial_water
        type(soil_hru_parameters), intent(in) :: coefficients
        type(soil_inputs), intent(in) :: inputs
        type(soil_solution) :: solution
        select case (method)
        case (mgb_soil_method)
            solution = solve_mgb_soil(initial_water, coefficients, inputs)
        case default
            error stop 'Unknown soil method'
        end select
    end function solve_soil

end module soil
