module river_types

    use configuration_types, only: &
        & max_subbasin_count, &
        & max_muskingum_reach_count
    use river_extension_types, only: &
        & boundary_data, &
        & river_boundary_conditions, &
        & wind_data, &
        & connection_geometry, &
        & connection_state, &
        & allocate_boundary_conditions
    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: reservoir_boundary
    public :: routing_options
    public :: river_parameters
    public :: river_boundaries
    public :: land_river_exchange
    public :: river_state
    public :: allocate_river_parameters
    public :: allocate_river_boundaries
    public :: allocate_land_river_exchange
    public :: allocate_river_state

    type :: routing_options
        real(real32) :: reference_discharge_coefficient = 0.333
        real(real32) :: reference_discharge_exponent = 0.7
        integer(int32) :: muskingum_substep_count = 24
        integer(int32) :: boundaries_enabled = 0
        integer(int32) :: wind_stress_enabled = 0
        integer(int32) :: lateral_connections_enabled = 0
        integer(int32) :: routing_mode = 0
        integer(int32) :: pseudo_2d_enabled = 0
        integer(int32) :: thread_count = 0
        real(real64) :: courant_alpha = 0
        real(real64) :: downstream_water_surface_slope = 0
        real(real64) :: overland_flow_width = 0
        real(real64) :: overland_manning_n = 0
    end type routing_options

    type :: river_parameters
        type(wind_data) :: wind
        type(connection_geometry) :: connections
        integer(int32) :: inertial_catchment_count = 0
        integer(int32), allocatable :: routing_method(:)
        integer(int32), allocatable :: muskingum_reach_count(:)
        real(real32), allocatable :: muskingum_timestep(:)
        real(real32), allocatable :: wave_celerity(:)
        real(real32), allocatable :: reference_q(:)
        integer(int32), allocatable :: upstream_topology(:, :)
        real(real64), allocatable :: stage_table(:, :)
        real(real64), allocatable :: volume_table(:, :)
        real(real64), allocatable :: area_table(:, :)
        integer(int32), allocatable :: routing_downstream_catchment(:)
    end type river_parameters

    type :: reservoir_boundary
        logical, allocatable :: release_active(:)
        real(real64), allocatable :: requested_release(:)  ! m3/s at this substep boundary
        logical, allocatable :: storage_limit_active(:)
        real(real64), allocatable :: maximum_storage(:)    ! m3, current prescribed method
    end type reservoir_boundary

    type :: river_boundaries
        type(boundary_data) :: prescribed
        type(river_boundary_conditions) :: current
        type(reservoir_boundary) :: reservoirs
        integer(int32) :: substitution_count = 0
        integer(int32), allocatable :: substitution_enabled(:)
        integer(int32), allocatable :: substitution_catchment(:)
        real(real32), allocatable :: substituted_q(:, :)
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
        real(real64), allocatable :: face_q(:)
        real(real64), allocatable :: neighbor_q(:)
        integer(int32), allocatable :: stage_table_index(:)
        real(real32), allocatable :: previous_outer_discharge(:)
    end type river_state

contains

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

    subroutine allocate_river_boundaries( &
        & data, &
        & catchment_count, &
        & substitution_count, &
        & timestep_count)

        type(river_boundaries), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count
        integer(int32), intent(in) :: substitution_count
        integer(int32), intent(in) :: timestep_count

        call allocate_boundary_conditions( &
            & data%current, &
            & catchment_count)
        allocate (data%reservoirs%release_active(catchment_count))
        allocate (data%reservoirs%requested_release(catchment_count))
        allocate (data%reservoirs%storage_limit_active(catchment_count))
        allocate (data%reservoirs%maximum_storage(catchment_count))
        data%reservoirs%release_active = .false.
        data%reservoirs%storage_limit_active = .false.
        allocate (data%substituted_q(substitution_count, timestep_count))
        allocate (data%substitution_catchment(max_subbasin_count))
        allocate (data%substitution_enabled(catchment_count))
    end subroutine allocate_river_boundaries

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
        allocate (data%face_q(catchment_count))
        allocate (data%neighbor_q(catchment_count))
        allocate (data%stage_table_index(catchment_count))
        allocate (data%previous_outer_discharge(catchment_count))
    end subroutine allocate_river_state

end module river_types
