module river_extension_types

    use, intrinsic :: iso_fortran_env, only: &
        & int32, &
        & real64
    implicit none
    private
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
        real(real64), allocatable :: requested_volume(:) ! Signed m3 per outer interval.
        real(real64), allocatable :: accepted_volume(:)  ! Signed m3 per outer interval.
        real(real64), allocatable :: unmet_volume(:)     ! Absolute curtailed m3 per interval.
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

end module river_extension_types
