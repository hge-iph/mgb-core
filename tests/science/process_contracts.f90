program process_contracts
    use, intrinsic :: iso_fortran_env, only: real32, real64
    use land_types, only: &
        & soil_hru_parameters, &
        & soil_inputs, &
        & soil_solution, &
        & single_layer_method, &
        & interception_solution, &
        & evapotranspiration_inputs, &
        & radiation_inputs, &
        & radiation_fluxes, &
        & evapotranspiration_memory, &
        & evapotranspiration_context, &
        & penman_monteith_method
    use soil_water_balance, only: &
        & solve_soil
    use canopy_interception, only: &
        & solve_interception
    use surface_energy_radiation, only: &
        & compute_net_radiation
    use surface_energy_evapotranspiration, only: &
        & prepare_evapotranspiration, &
        & compute_soil_et
    implicit none
    type(soil_hru_parameters) :: coefficients
    type(soil_inputs) :: inputs
    type(soil_solution) :: solution
    type(interception_solution) :: canopy
    type(radiation_inputs) :: radiation_input
    type(radiation_fluxes) :: radiation_flux
    type(evapotranspiration_inputs) :: et_input
    type(evapotranspiration_memory) :: first_memory
    type(evapotranspiration_memory) :: second_memory
    type(evapotranspiration_context) :: first_context
    type(evapotranspiration_context) :: second_context
    real(real64) :: initial_water
    real(real64) :: residual
    real(real64) :: et
    integer :: scenario

    coefficients = soil_hru_parameters(200._real64, 0.2_real64, 4._real64, 1._real64, 0.5_real64, 0._real64, 0.1_real64, 0._real64)
    inputs = soil_inputs(5._real64, 2._real64, 0._real64, 10._real64, 86400._real32, .false.)
    do scenario = 1, 4
        select case (scenario)
        case (1)
            initial_water = 100._real64
        case (2)
            initial_water = 0._real64
            inputs%throughfall = 0._real64
            inputs%et_demand = 20._real64
        case (3)
            initial_water = 199._real64
            inputs%throughfall = 50._real64
            inputs%et_demand = 3._real64
        case (4)
            initial_water = 0._real64
            inputs%throughfall = 0._real64
            inputs%et_demand = 0.01_real64
            inputs%timestep = 3600._real32
            coefficients%max_capillary_flux = 2._real64
        end select
        solution = solve_soil(single_layer_method, initial_water, coefficients, inputs, 10._real32)
        residual = initial_water + inputs%throughfall + solution%fluxes%capillary_rise &
            & - solution%water - solution%fluxes%actual_et - solution%fluxes%surface_runoff &
            & - solution%fluxes%subsurface_drainage - solution%fluxes%groundwater_drainage
        if (abs(residual) > 1.e-12_real64) error stop 'Soil accepted fluxes violate their water balance'
        if (solution%water < 0 .or. solution%water > coefficients%max_water) error stop 'Soil storage bounds'
        if (solution%fluxes%actual_et < 0) error stop 'Negative accepted soil ET'
        if (solution%fluxes%actual_et > inputs%et_demand) error stop 'Accepted ET exceeds demand'
    end do

    coefficients%floodplain_infiltration_rate = 4._real64
    inputs = soil_inputs(0._real64, 0._real64, 2._real64, 10._real64, 86400._real32, .true.)
    solution = solve_soil(single_layer_method, 100._real64, coefficients, inputs, 10._real32)
    if (abs(solution%fluxes%floodplain_infiltration - 0.4_real64) > 1.e-12_real64) error stop 'Floodplain exchange'
    inputs%floodplain_coupling = .false.
    solution = solve_soil(single_layer_method, 100._real64, coefficients, inputs, 10._real32)
    if (solution%fluxes%floodplain_infiltration /= 0._real64) error stop 'Inactive floodplain exchange'

    canopy = solve_interception(0.1_real64, 5._real64, 2._real64, 0.2_real64, 86400._real32, 0.4_real32)
    residual = 0.1_real64 + 5._real64 - canopy%water - canopy%throughfall - canopy%evaporation
    if (abs(residual) > 1.e-14_real64) error stop 'Canopy balance'
    if (abs(canopy%remaining_energy_fraction) > 1.e-14_real64) error stop 'Wet canopy energy share'
    canopy = solve_interception(0._real64, 0._real64, 2._real64, 0.2_real64, 86400._real32, 0.4_real32)
    if (canopy%remaining_energy_fraction /= 1._real64) error stop 'Dry canopy energy share'

    radiation_input = radiation_inputs(15._real64, 25._real64, 24._real64, 70._real64, 0.2_real64, -10._real64, 100, 1, 2)
    radiation_flux = compute_net_radiation(radiation_input)
    et_input = evapotranspiration_inputs(100._real64, 200._real64, 100._real64, 25._real64, 2._real64, 2._real64, 100._real64)
    first_context = prepare_evapotranspiration(penman_monteith_method, et_input, radiation_flux, 86400._real32, first_memory, &
        & 0.8_real32)
    first_memory%resistance_factor = first_context%next_resistance_factor
    et_input%water = 0._real64
    first_context = prepare_evapotranspiration(penman_monteith_method, et_input, radiation_flux, 86400._real32, first_memory, &
        & 0.8_real32)
    second_context = prepare_evapotranspiration(penman_monteith_method, et_input, radiation_flux, 86400._real32, second_memory, &
        & 0.8_real32)
    if (first_context%next_resistance_factor /= first_memory%resistance_factor) error stop 'Dry-soil ET carry'
    if (second_context%next_resistance_factor /= 0._real64) error stop 'ET memory leaked across instances'
    if (first_memory%resistance_factor <= 0._real64) error stop 'ET memory preparation'
    if (second_memory%resistance_factor /= 0._real64) error stop 'ET calculation mutated input memory'
    et = compute_soil_et(penman_monteith_method, first_context, 0._real64)
    if (et /= 0._real64) error stop 'Soil ET ignores canopy energy share'
end program process_contracts
