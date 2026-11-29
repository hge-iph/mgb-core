module catchment_runoff_routing

    use catchment_linear_stores, only: &
        & calculate_catchment_time_of_concentration, &
        & update_catchment_routing
    implicit none
    private
    public :: calculate_catchment_time_of_concentration, update_catchment_routing

end module catchment_runoff_routing
