module land_types

    use configuration_types, only: &
        & max_hru_count, &
        & max_subbasin_count, &
        & max_muskingum_reach_count
    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: radiation_inputs
    public :: radiation_fluxes
    public :: evapotranspiration_inputs
    public :: evapotranspiration_context
    public :: interception_solution
    public :: soil_hru_parameters
    public :: soil_inputs
    public :: soil_fluxes
    public :: soil_solution
    public :: penman_monteith_method
    public :: mgb_soil_method
    public :: soil_parameters
    public :: vegetation_parameters
    public :: catchment_parameters
    public :: soil_state
    public :: canopy_state
    public :: catchment_state
    public :: evapotranspiration_memory
    public :: allocate_soil_parameters

    type :: soil_parameters
        real(real32), allocatable :: max_soil_water_storage(:, :)
        real(real32), allocatable :: b_arno(:, :)
        real(real32), allocatable :: subsurface_conductivity(:, :)
        real(real32), allocatable :: groundwater_conductivity(:, :)
        real(real32), allocatable :: lambda_brooks_corey(:, :)
        real(real32), allocatable :: max_capillary_flux(:, :)
        real(real32), allocatable :: capillary_threshold_fraction(:, :)
        real(real32), allocatable :: floodplain_infiltration_rate(:, :)
    end type soil_parameters
    public :: allocate_vegetation_parameters

    type :: vegetation_parameters
        real(real32), allocatable :: albedo(:, :, :)
        real(real32), allocatable :: leaf_area_index(:, :, :)
        real(real32), allocatable :: vegetation_height(:, :, :)
        real(real32), allocatable :: surface_resistance(:, :, :)
    end type vegetation_parameters
    public :: allocate_catchment_parameters

    type :: catchment_parameters
        real(real32), allocatable :: specific_baseflow(:)
        real(real32), allocatable :: subsurface_routing_coefficient(:)
        real(real32), allocatable :: groundwater_routing_coefficient(:)
        real(real32), allocatable :: surface_routing_coefficient(:)
        real(real32), allocatable :: time_of_concentration(:)
    end type catchment_parameters
    public :: allocate_soil_state

    type :: soil_state
        real(real64), allocatable :: soil_water_storage(:, :)
        real(real64), allocatable :: capillary_flux(:, :)
    end type soil_state
    public :: allocate_canopy_state

    type :: canopy_state
        real(real64), allocatable :: interception_storage(:, :)
    end type canopy_state
    public :: allocate_catchment_state

    type :: catchment_state
        real(real64), allocatable :: groundwater_storage(:)
        real(real64), allocatable :: subsurface_storage(:)
        real(real64), allocatable :: surface_storage(:)
    end type catchment_state

    type :: evapotranspiration_memory
        real(real64) :: resistance_factor = 0.0
    end type evapotranspiration_memory

    integer(int32), parameter :: penman_monteith_method = 1
    integer(int32), parameter :: mgb_soil_method = 1

    type :: radiation_inputs
        real(real64) :: solar
        real(real64) :: temperature
        real(real64) :: previous_temperature
        real(real64) :: relative_humidity
        real(real64) :: albedo
        real(real64) :: latitude
        integer(int32) :: day_of_year
        integer(int32) :: use_timeseries
        integer(int32) :: monthly_option
    end type radiation_inputs

    type :: radiation_fluxes
        real(real64) :: latent_heat
        real(real64) :: net_radiation
        real(real64) :: top_radiation
        real(real64) :: shortwave_radiation
        real(real64) :: actual_vapour_pressure
        real(real64) :: saturation_vapour_pressure
    end type radiation_fluxes

    type :: evapotranspiration_inputs
        real(real64) :: water
        real(real64) :: max_water
        real(real64) :: air_pressure
        real(real64) :: temperature
        real(real64) :: wind
        real(real64) :: vegetation_height
        real(real64) :: surface_resistance
    end type evapotranspiration_inputs

    type :: evapotranspiration_context
        real(real64) :: wet_canopy_demand
        real(real64) :: open_water_demand
        real(real64) :: vapour_slope
        real(real64) :: net_radiation
        real(real64) :: air_density
        real(real64) :: vapour_deficit
        real(real64) :: aerodynamic_resistance
        real(real64) :: psychrometric_constant
        real(real64) :: surface_resistance
        real(real64) :: latent_heat
        real(real32) :: timestep
        real(real64) :: next_resistance_factor
    end type evapotranspiration_context

    type :: interception_solution
        real(real64) :: water
        real(real64) :: throughfall
        real(real64) :: evaporation
        real(real64) :: remaining_energy_fraction
    end type interception_solution

    type :: soil_hru_parameters
        real(real64) :: max_water
        real(real64) :: arno_shape
        real(real64) :: subsurface_conductivity
        real(real64) :: groundwater_conductivity
        real(real64) :: pore_size_index
        real(real64) :: max_capillary_flux
        real(real64) :: capillary_threshold
        real(real64) :: floodplain_infiltration_rate
    end type soil_hru_parameters

    type :: soil_inputs
        real(real64) :: throughfall
        real(real64) :: et_demand
        real(real64) :: flooded_area
        real(real64) :: catchment_area
        real(real32) :: timestep
        integer(int32) :: routing_method
    end type soil_inputs

    type :: soil_fluxes
        real(real64) :: actual_et
        real(real64) :: surface_runoff
        real(real64) :: subsurface_drainage
        real(real64) :: groundwater_drainage
        real(real64) :: capillary_rise
        real(real64) :: floodplain_infiltration
    end type soil_fluxes

    type :: soil_solution
        real(real64) :: water
        type(soil_fluxes) :: fluxes
    end type soil_solution

contains

    subroutine allocate_soil_parameters( &
        & data, &
        & hru_count, &
        & subbasin_count)

        type(soil_parameters), intent(inout) :: data
        integer(int32), intent(in) :: hru_count
        integer(int32), intent(in) :: subbasin_count

        allocate (data%lambda_brooks_corey(subbasin_count, hru_count))
        allocate (data%max_capillary_flux(subbasin_count, hru_count))
        allocate (data%capillary_threshold_fraction(subbasin_count, hru_count))
        allocate (data%max_soil_water_storage(subbasin_count, hru_count))
        allocate (data%b_arno(subbasin_count, hru_count))
        allocate (data%subsurface_conductivity(subbasin_count, hru_count))
        allocate (data%groundwater_conductivity(subbasin_count, hru_count))
        allocate (data%floodplain_infiltration_rate(subbasin_count, hru_count))
    end subroutine allocate_soil_parameters

    subroutine allocate_vegetation_parameters( &
        & data, &
        & climate_region_count, &
        & hru_count)

        type(vegetation_parameters), intent(inout) :: data
        integer(int32), intent(in) :: climate_region_count
        integer(int32), intent(in) :: hru_count

        allocate (data%albedo(hru_count, 12, climate_region_count))
        allocate (data%leaf_area_index(hru_count, 12, climate_region_count))
        allocate (data%vegetation_height(hru_count, 12, climate_region_count))
        allocate (data%surface_resistance(hru_count, 12, climate_region_count))
    end subroutine allocate_vegetation_parameters

    subroutine allocate_catchment_parameters( &
        & data, &
        & catchment_count, &
        & subbasin_count)

        type(catchment_parameters), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count
        integer(int32), intent(in) :: subbasin_count

        allocate (data%subsurface_routing_coefficient(subbasin_count))
        allocate (data%groundwater_routing_coefficient(subbasin_count))
        allocate (data%surface_routing_coefficient(subbasin_count))
        allocate (data%specific_baseflow(subbasin_count))
        allocate (data%time_of_concentration(catchment_count))
    end subroutine allocate_catchment_parameters

    subroutine allocate_soil_state( &
        & data, &
        & catchment_count, &
        & hru_count)

        type(soil_state), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count
        integer(int32), intent(in) :: hru_count

        allocate (data%capillary_flux(catchment_count, hru_count))
        allocate (data%soil_water_storage(catchment_count, hru_count))
    end subroutine allocate_soil_state

    subroutine allocate_canopy_state( &
        & data, &
        & catchment_count, &
        & hru_count)

        type(canopy_state), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count
        integer(int32), intent(in) :: hru_count

        allocate (data%interception_storage(catchment_count, hru_count))
    end subroutine allocate_canopy_state

    subroutine allocate_catchment_state( &
        & data, &
        & catchment_count)

        type(catchment_state), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count

        allocate (data%groundwater_storage(catchment_count))
        allocate (data%subsurface_storage(catchment_count))
        allocate (data%surface_storage(catchment_count))
    end subroutine allocate_catchment_state

end module land_types
