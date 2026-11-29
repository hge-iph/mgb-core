module canopy_storage_capacity

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: solve_interception

contains

    pure function solve_interception( &
        & initial_water, &
        & precipitation, &
        & leaf_area_index, &
        & wet_canopy_demand, &
        & timestep) result(solution)
        use land_types, only: &
            & interception_solution
        real(real64), intent(in) :: initial_water
        real(real64), intent(in) :: precipitation
        real(real64), intent(in) :: leaf_area_index
        real(real64), intent(in) :: wet_canopy_demand
        real(real32), intent(in) :: timestep
        type(interception_solution) :: solution
        real(real64) :: maximum_water
        real(real64) :: available_water

        maximum_water = 0.4*leaf_area_index*(timestep/86400.)
        available_water = min(initial_water + precipitation, maximum_water)
        solution%throughfall = precipitation - (available_water - initial_water)
        solution%evaporation = min(wet_canopy_demand, available_water)
        solution%water = available_water - solution%evaporation
        solution%remaining_energy_fraction = (wet_canopy_demand - solution%evaporation)/wet_canopy_demand
    end function solve_interception

end module canopy_storage_capacity
