module canopy_storage_capacity

    use, intrinsic :: iso_fortran_env, only: real32, real64
    implicit none
    private
    public :: solve_interception

contains

    pure function solve_interception( &
        & initial_water, &
        & precipitation, &
        & leaf_area_index, &
        & wet_canopy_demand, &
        & timestep, &
        & storage_per_lai) result(solution)
        use land_types, only: &
            & interception_solution
        real(real64), intent(in) :: initial_water
        real(real64), intent(in) :: precipitation
        real(real64), intent(in) :: leaf_area_index
        real(real64), intent(in) :: wet_canopy_demand
        real(real32), intent(in) :: timestep
        real(real32), intent(in) :: storage_per_lai
        type(interception_solution) :: solution
        real(real64) :: maximum_water
        real(real64) :: available_water

        associate ( &
            & p_through => solution%throughfall, &               ! throughfall [mm/step]
            & et_canopy => solution%evaporation, &               ! evaporation [mm/step]
            & w_next => solution%water, &                        ! water [mm]
            & f_energy => solution%remaining_energy_fraction)    ! remaining energy fraction [1]

            maximum_water = storage_per_lai*leaf_area_index*(timestep/86400.)
            available_water = min(initial_water + precipitation, maximum_water)
            p_through = precipitation - (available_water - initial_water)
            et_canopy = min(wet_canopy_demand, available_water)
            w_next = available_water - et_canopy
            f_energy = (wet_canopy_demand - et_canopy)/wet_canopy_demand
        end associate
    end function solve_interception

end module canopy_storage_capacity
