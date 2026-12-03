program process_contracts
    use, intrinsic :: iso_fortran_env, only: real64, real32
    use canopy_storage_capacity, only: solve_interception
    use soil_single_layer, only: solve_single_layer
    use penman_monteith, only: calculate_penman_monteith
    implicit none
    real(real64) :: water
    real(real64) :: initial
    real(real64) :: rain
    real(real64) :: demand
    real(real64) :: et
    real(real64) :: cap
    real(real64) :: runoff
    real(real64) :: subsurface
    real(real64) :: groundwater
    real(real64) :: infiltration
    real(real64) :: canopy
    real(real64) :: evap
    real(real64) :: fraction
    real(real64) :: soil_et
    real(real64) :: open_et
    real(real64) :: wet_et
    real(real64) :: memory
    real(real64) :: previous
    real(real32) :: dt
    integer :: scenario

    do scenario = 1, 6
        dt = 86400
        initial = 100
        rain = 5
        demand = 2
        cap = 0
        select case (scenario)
        case (2)
            initial = 0
            rain = 0
            demand = 20
        case (3)
            initial = 199
            rain = 50
        case (4)
            initial = 0
            rain = 0
            demand = 0.01
            dt = 3600
            cap = 2
        case (5, 6)
            rain = 0
            demand = 0
        end select
        water = initial
        et = demand
        call solve_single_layer( &
            & rain, &
            & et, &
            & water, &
            & 200._real64, &
            & 0.2_real64, &
            & 4._real64, &
            & 1._real64, &
            & 0.5_real64, &
            & runoff, &
            & subsurface, &
            & groundwater, &
            & cap, &
            & 0.1_real64, &
            & infiltration, &
            & dt, &
            & scenario == 5, &
            & 10._real64, &
            & 4._real64, &
            & 2._real64, &
            & 10._real32)
        if (abs(initial + rain + infiltration + cap - water - et - runoff - subsurface - groundwater) > 1.e-12_real64) then
            error stop 'Soil water balance'
        end if
        if (et < 0 .or. et > demand .or. water < 0 .or. water > 200) error stop 'Accepted soil flux and storage bounds'
        if (scenario == 5 .and. abs(infiltration - 0.4_real64) > 1.e-12_real64) error stop 'Floodplain infiltration'
        if (scenario /= 5 .and. infiltration /= 0) error stop 'Inactive floodplain coupling'
    end do
    canopy = 0.1_real64
    rain = 5
    call solve_interception( &
        & rain, &
        & canopy, &
        & 2._real64, &
        & 0.2_real64, &
        & evap, &
        & fraction, &
        & 0.4_real32, &
        & 86400._real32)
    if (abs(5.1_real64 - canopy - rain - evap) > 1.e-14_real64 .or. fraction /= 0) error stop 'Wet canopy balance'
    rain = 0
    canopy = 0
    call solve_interception( &
        & rain, &
        & canopy, &
        & 2._real64, &
        & 0.2_real64, &
        & evap, &
        & fraction, &
        & 0.4_real32, &
        & 86400._real32)
    if (fraction /= 1) error stop 'Dry canopy energy share'
    memory = 0
    do scenario = 1, 2
        water = merge(100._real64, 0._real64, scenario == 1)
        previous = memory
        call calculate_penman_monteith( &
            & water, &
            & 200._real64, &
            & 100._real64, &
            & 25._real64, &
            & 2._real64, &
            & 2._real64, &
            & 100._real64, &
            & 2.45_real64, &
            & 10._real64, &
            & 2._real64, &
            & 3._real64, &
            & wet_et, &
            & open_et, &
            & soil_et, &
            & 86400._real32, &
            & 0.8_real32, &
            & memory)
        if (memory <= 0 .or. wet_et <= 0 .or. open_et <= 0) error stop 'ET demand or resistance factor'
        if (scenario == 2 .and. previous /= memory) error stop 'Dry HRU lost previous resistance factor'
    end do
end program process_contracts
