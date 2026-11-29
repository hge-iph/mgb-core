module advance
    use, intrinsic :: iso_fortran_env, only: int32, real32
    implicit none
    private
    public :: advance_one_step
contains
    subroutine advance_one_step( &
        & settings, &
        & clock, &
        & basin, &
        & channels, &
        & weather_options, &
        & weather, &
        & soil_coefficients, &
        & vegetation, &
        & catchment_coefficients, &
        & soil_storage, &
        & canopy, &
        & stores, &
        & routing_settings, &
        & river_coefficients, &
        & boundaries, &
        & exchange, &
        & hydraulics, &
        & reservoir_inputs, &
        & diagnostics, &
        & et_memory, &
        & i_step)
        use configuration_types, only: &
            & run_settings, &
            & simulation_clock
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use meteorology_types, only: &
            & meteorological_options, &
            & atmospheric_forcing
        use land_types, only: &
            & soil_parameters, &
            & vegetation_parameters, &
            & catchment_parameters, &
            & soil_state, &
            & canopy_state, &
            & catchment_state, &
            & evapotranspiration_memory
        use river_types, only: &
            & routing_options, &
            & river_parameters, &
            & river_boundaries, &
            & land_river_exchange, &
            & river_state
        use reservoir_types, only: &
            & reservoir_data
        use diagnostics_types, only: &
            & water_diagnostics
        use land_step, only: &
            & advance_land
        use river_step, only: &
            & advance_river_system

        type(run_settings), intent(in) :: settings
        type(simulation_clock), intent(in) :: clock
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(meteorological_options), intent(in) :: weather_options
        type(atmospheric_forcing), intent(in) :: weather
        type(soil_parameters), intent(in) :: soil_coefficients
        type(vegetation_parameters), intent(in) :: vegetation
        type(catchment_parameters), intent(in) :: catchment_coefficients
        type(soil_state), intent(inout) :: soil_storage
        type(canopy_state), intent(inout) :: canopy
        type(catchment_state), intent(inout) :: stores
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(in) :: river_coefficients
        type(river_boundaries), intent(inout) :: boundaries
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics
        type(reservoir_data), intent(in) :: reservoir_inputs
        type(water_diagnostics), intent(inout) :: diagnostics
        type(evapotranspiration_memory), intent(inout) :: et_memory
        integer(int32), intent(in) :: i_step

        associate ( &
            & river_method => river_coefficients%routing_method, &
            & use_subst => boundaries%substitution_enabled, &
            & a_flood => hydraulics%current_flooded_area, &             ! current flooded area [km2]
            & q_outer_prev => hydraulics%previous_outer_discharge, &    ! previous outer discharge [m3/s]
            & q_river => hydraulics%inertial_q)                         ! inertial discharge [m3/s]

            call advance_land( &
                & settings, &
                & clock, &
                & basin, &
                & weather_options, &
                & weather, &
                & soil_coefficients, &
                & vegetation, &
                & catchment_coefficients, &
                & soil_storage, &
                & canopy, &
                & stores, &
                & river_method, &
                & use_subst, &
                & exchange, &
                & a_flood, &
                & diagnostics, &
                & et_memory)

            call advance_river_system( &
                & settings, &
                & basin, &
                & channels, &
                & routing_settings, &
                & river_coefficients, &
                & boundaries, &
                & exchange, &
                & hydraulics, &
                & reservoir_inputs, &
                & diagnostics, &
                & i_step)

            q_outer_prev = real(q_river, real32)
        end associate
    end subroutine advance_one_step
end module advance
