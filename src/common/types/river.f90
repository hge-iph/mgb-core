module river_types

    use configuration_types, only: &
        & max_subbasin_count, &
        & max_muskingum_reach_count
    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: routing_options
    public :: river_parameters
    public :: river_boundaries
    public :: land_river_exchange
    public :: river_state
    public :: allocate_river_parameters
    public :: allocate_land_river_exchange
    public :: allocate_river_state

    public :: time_series
    public :: boundary_definition
    public :: boundary_data
    public :: river_boundary_conditions
    public :: wind_data
    public :: connection_geometry
    public :: connection_state
    public :: boundary_discharge
    public :: boundary_stage
    public :: series_constant
    public :: series_instantaneous
    public :: series_interval_mean
    public :: connection_open
    public :: connection_overbank
    public :: allocate_boundary_conditions

    integer(int32), parameter :: boundary_discharge = 1
    integer(int32), parameter :: boundary_stage = 2
    integer(int32), parameter :: series_constant = 1
    integer(int32), parameter :: series_instantaneous = 2
    integer(int32), parameter :: series_interval_mean = 3
    integer(int32), parameter :: connection_open = 1
    integer(int32), parameter :: connection_overbank = 2

    type :: time_series
        character(64) :: id = ''
        real(real64), allocatable :: time(:)  ! Seconds relative to simulation start.
        real(real64), allocatable :: value(:)
    end type time_series

    type :: boundary_definition
        character(64) :: id = ''
        integer(int32) :: catchment = 0
        integer(int32) :: condition = 0
        integer(int32) :: mode = 0
        real(real64) :: constant_value = 0
        integer(int32) :: series_index = 0
    end type boundary_definition

    type :: boundary_data
        logical :: enabled = .false.
        type(boundary_definition), allocatable :: definitions(:)
        type(time_series), allocatable :: series(:)
    end type boundary_data

    type :: river_boundary_conditions
        logical, allocatable :: discharge_active(:)
        logical, allocatable :: stage_active(:)
        real(real64), allocatable :: discharge(:) ! Requested m3/s averaged over the substep.
        real(real64), allocatable :: stage(:)     ! External downstream elevation [m].
    end type river_boundary_conditions

    type :: wind_data
        logical :: enabled = .false.
        real(real64), allocatable :: azimuth(:)             ! Downstream bearing [degrees].
        real(real64), allocatable :: stress_coefficient(:)  ! Effective dimensionless coefficient.
        integer(int32), allocatable :: direction_series_index(:)
        type(time_series), allocatable :: direction_series(:)
    end type wind_data

    type :: connection_geometry
        integer(int32) :: count = 0
        character(64), allocatable :: connection_id(:)
        integer(int32), allocatable :: from_catchment(:)
        integer(int32), allocatable :: to_catchment(:)
        integer(int32), allocatable :: mode(:)
        real(real64), allocatable :: width(:)          ! m
        real(real64), allocatable :: distance(:)       ! m
        real(real64), allocatable :: manning_n(:)      ! s/m**(1/3)
        real(real64), allocatable :: sill_elevation(:) ! m in the geometry datum.
    end type connection_geometry

    type :: connection_state
        real(real64), allocatable :: discharge(:) ! Accepted signed connection flow [m3/s].
    end type connection_state

    type :: routing_options
        real(real32) :: reference_discharge_coefficient = 0.333
        real(real32) :: reference_discharge_exponent = 0.7
        integer(int32) :: muskingum_substep_count = 24
        integer(int32) :: boundaries_enabled = 0
        integer(int32) :: wind_stress_enabled = 0
        integer(int32) :: lateral_connections_enabled = 0
        integer(int32) :: routing_mode = 0
        integer(int32) :: thread_count = 0
        real(real64) :: courant_alpha = 0
        real(real64) :: downstream_water_surface_slope = 0
    end type routing_options

    type :: river_parameters
        type(wind_data) :: wind
        type(connection_geometry) :: connections
        integer(int32) :: inertial_catchment_count = 0
        integer(int32), allocatable :: routing_method(:)
        integer(int32), allocatable :: muskingum_reach_count(:)
        ! Keep the same substep duration in coefficient and integrated-volume calculations.
        real(real64), allocatable :: muskingum_timestep(:)
        real(real32), allocatable :: wave_celerity(:)
        real(real32), allocatable :: reference_q(:)
        integer(int32), allocatable :: upstream_topology(:, :)
        real(real64), allocatable :: stage_table(:, :)
        real(real64), allocatable :: volume_table(:, :)
        real(real64), allocatable :: area_table(:, :)
        integer(int32), allocatable :: routing_downstream_catchment(:)
    end type river_parameters

    type :: river_boundaries
        type(boundary_data) :: prescribed
    end type river_boundaries

    type :: land_river_exchange
        real(real64), allocatable :: catchment_q_previous(:)
        real(real64), allocatable :: catchment_q_current(:)
        real(real64), allocatable :: groundwater_q(:)
        real(real64), allocatable :: subsurface_q(:)
        real(real64), allocatable :: surface_q(:)
        real(real64), allocatable :: floodplain_infiltration(:)
        real(real64), allocatable :: open_water_evaporation_q(:)
        real(real64), allocatable :: potential_open_water_et(:)
        real(real64), allocatable :: potential_top_radiation_et(:)
        real(real64), allocatable :: potential_surface_radiation_et(:)
        real(real32), allocatable :: throughfall(:)
    end type land_river_exchange

    type :: river_state
        type(connection_state) :: connections
        real(real64), allocatable :: incoming_q_previous(:)
        real(real64), allocatable :: outgoing_q_previous(:)
        real(real64), allocatable :: incoming_q_current(:)
        real(real64), allocatable :: outgoing_q_current(:)
        real(real64), allocatable :: incoming_groundwater_fraction_current(:)
        real(real64), allocatable :: incoming_subsurface_fraction_current(:)
        real(real64), allocatable :: incoming_surface_fraction_current(:)
        real(real64), allocatable :: outgoing_groundwater_fraction_current(:)
        real(real64), allocatable :: outgoing_subsurface_fraction_current(:)
        real(real64), allocatable :: outgoing_surface_fraction_current(:)
        real(real64), allocatable :: groundwater_routing_volume(:)
        real(real64), allocatable :: subsurface_routing_volume(:)
        real(real64), allocatable :: surface_routing_volume(:)
        real(real64), allocatable :: incoming_q_boundary(:, :)
        real(real64), allocatable :: outgoing_q_boundary(:, :)
        real(real64), allocatable :: initial_river_q(:, :)
        real(real64), allocatable :: flow_velocity(:)
        real(real64), allocatable :: incoming_groundwater_fraction_previous(:)
        real(real64), allocatable :: incoming_subsurface_fraction_previous(:)
        real(real64), allocatable :: incoming_surface_fraction_previous(:)
        real(real64), allocatable :: outgoing_groundwater_fraction_previous(:)
        real(real64), allocatable :: outgoing_subsurface_fraction_previous(:)
        real(real64), allocatable :: outgoing_surface_fraction_previous(:)
        real(real64), allocatable :: inertial_q(:)
        real(real64), allocatable :: upstream_q(:)
        real(real64), allocatable :: current_water_volume(:)
        real(real64), allocatable :: previous_water_volume(:)
        real(real64), allocatable :: current_flooded_area(:)
        real(real64), allocatable :: water_depth(:)
        real(real64), allocatable :: water_surface_elevation(:)
        real(real64), allocatable :: neighbor_q(:)
        integer(int32), allocatable :: stage_table_index(:)
        real(real32), allocatable :: previous_outer_discharge(:)
    end type river_state

contains

    subroutine allocate_boundary_conditions( &
        & data, &
        & catchment_count)
        type(river_boundary_conditions), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count

        allocate (data%discharge_active(catchment_count))
        allocate (data%stage_active(catchment_count))
        allocate (data%discharge(catchment_count))
        allocate (data%stage(catchment_count))
        data%discharge_active = .false.
        data%stage_active = .false.
        data%discharge = 0
        data%stage = 0
    end subroutine allocate_boundary_conditions


    subroutine allocate_river_parameters( &
        & data, &
        & catchment_count)

        type(river_parameters), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count

        allocate (data%muskingum_reach_count(catchment_count))
        allocate (data%muskingum_timestep(catchment_count))
        allocate (data%wave_celerity(catchment_count))
        allocate (data%reference_q(catchment_count))
        allocate (data%upstream_topology(catchment_count, 10))
        allocate (data%stage_table(102, catchment_count))
        allocate (data%volume_table(102, catchment_count))
        allocate (data%area_table(102, catchment_count))
        allocate (data%routing_downstream_catchment(catchment_count))
        allocate (data%routing_method(catchment_count))
    end subroutine allocate_river_parameters



    subroutine allocate_land_river_exchange( &
        & data, &
        & catchment_count)

        type(land_river_exchange), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count

        allocate (data%catchment_q_previous(catchment_count))
        allocate (data%catchment_q_current(catchment_count))
        allocate (data%groundwater_q(catchment_count))
        allocate (data%subsurface_q(catchment_count))
        allocate (data%surface_q(catchment_count))
        allocate (data%floodplain_infiltration(catchment_count))
        allocate (data%open_water_evaporation_q(catchment_count))
        allocate (data%potential_open_water_et(catchment_count))
        allocate (data%potential_top_radiation_et(catchment_count))
        allocate (data%potential_surface_radiation_et(catchment_count))
        allocate (data%throughfall(catchment_count))
    end subroutine allocate_land_river_exchange

    subroutine allocate_river_state( &
        & data, &
        & catchment_count, &
        & substep_count)

        integer(int32), intent(in) :: substep_count
        type(river_state), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count

        allocate (data%initial_river_q(catchment_count, max_muskingum_reach_count + 1))
        allocate (data%incoming_q_boundary(catchment_count + 1, substep_count + 1))
        allocate (data%outgoing_q_boundary(catchment_count + 1, substep_count + 1))
        allocate (data%incoming_q_previous(catchment_count + 1))
        allocate (data%outgoing_q_previous(catchment_count))
        allocate (data%incoming_q_current(catchment_count + 1))
        allocate (data%outgoing_q_current(catchment_count))
        allocate (data%incoming_groundwater_fraction_current(catchment_count + 1))
        allocate (data%incoming_subsurface_fraction_current(catchment_count + 1))
        allocate (data%incoming_surface_fraction_current(catchment_count + 1))
        allocate (data%outgoing_groundwater_fraction_current(catchment_count + 1))
        allocate (data%outgoing_subsurface_fraction_current(catchment_count + 1))
        allocate (data%outgoing_surface_fraction_current(catchment_count + 1))
        allocate (data%groundwater_routing_volume(catchment_count))
        allocate (data%subsurface_routing_volume(catchment_count))
        allocate (data%surface_routing_volume(catchment_count))
        allocate (data%flow_velocity(catchment_count))
        allocate (data%incoming_groundwater_fraction_previous(catchment_count + 1))
        allocate (data%incoming_subsurface_fraction_previous(catchment_count + 1))
        allocate (data%incoming_surface_fraction_previous(catchment_count + 1))
        allocate (data%outgoing_groundwater_fraction_previous(catchment_count))
        allocate (data%outgoing_subsurface_fraction_previous(catchment_count))
        allocate (data%outgoing_surface_fraction_previous(catchment_count))
        allocate (data%inertial_q(catchment_count))
        allocate (data%upstream_q(3))
        allocate (data%current_water_volume(catchment_count))
        allocate (data%previous_water_volume(catchment_count))
        allocate (data%current_flooded_area(catchment_count))
        allocate (data%water_depth(catchment_count))
        allocate (data%water_surface_elevation(catchment_count))
        allocate (data%neighbor_q(catchment_count))
        allocate (data%stage_table_index(catchment_count))
        allocate (data%previous_outer_discharge(catchment_count))
    end subroutine allocate_river_state

end module river_types
