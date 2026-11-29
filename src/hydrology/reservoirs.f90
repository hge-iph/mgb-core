module reservoirs

    implicit none
    private
    public :: initialize_reservoir_state


contains

    subroutine initialize_reservoir_state( &
        & reservoir_inputs)
        use reservoir_types, only: &
            & reservoir_data

        implicit none

        type(reservoir_data), intent(inout) :: reservoir_inputs

        reservoir_inputs%reservoir_index_by_catchment = 0
    end subroutine initialize_reservoir_state

end module reservoirs
