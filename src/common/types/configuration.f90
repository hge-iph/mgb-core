module configuration_types

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: run_settings
    public :: simulation_clock
    public :: io_settings
    public :: max_hru_count
    public :: max_subbasin_count
    public :: max_muskingum_reach_count
    public :: gravity
    public :: allocate_io_settings

    type :: run_settings
        real(real32) :: initial_soil_water_fraction = 0.15
        real(real32) :: unrestricted_et_soil_water_fraction = 0.8
        real(real32) :: canopy_storage_per_lai = 0.4       ! mm per unit LAI per day
        real(real32) :: subsurface_drainage_timescale = 10.0  ! days
        integer(int32) :: et_method = 1
        integer(int32) :: soil_method = 1
        integer(int32) :: timestep_count = 0
        real(real32) :: model_timestep = 0
        integer(int32) :: first_subbasin = 0
        integer(int32) :: last_subbasin = 0
    end type run_settings

    type :: simulation_clock
        integer(int32) :: day = 0
        integer(int32) :: month = 0
        integer(int32) :: year = 0
        integer(int32) :: hour = 0
        integer(int32) :: minute = 0
        integer(int32) :: day_of_year = 0
        real(real64) :: julian_day = 0
    end type simulation_clock

    type :: io_settings
        integer(int32) :: write_discharge = 0
        integer(int32) :: write_soil_water = 0
        integer(int32) :: write_water_surface_elevation = 0
        integer(int32) :: write_flooded_level = 0
        integer(int32) :: write_total_water_storage = 0
        integer(int32) :: write_runoff = 0
        integer(int32) :: write_surface_water = 0
        integer(int32) :: write_soil_saturation = 0
        integer(int32) :: write_evapotranspiration = 0
        integer(int32) :: write_interception_evaporation = 0
        integer(int32) :: write_soil_vegetation_evapotranspiration = 0
        integer(int32) :: write_open_water_evaporation = 0
        integer(int32) :: write_water_hru_evaporation = 0
        integer(int32) :: write_groundwater_storage = 0
        integer(int32) :: write_subsurface_storage = 0
        integer(int32) :: write_surface_storage = 0
        integer(int32) :: write_interception_storage = 0
        integer(int32) :: write_flooded_area = 0
        integer(int32) :: write_groundwater_flux = 0
        integer(int32) :: write_subsurface_flux = 0
        integer(int32) :: write_surface_flux = 0
        integer(int32) :: write_potential_open_water_evaporation = 0
        integer(int32) :: hotstart_write_mode = 0
        integer(int32) :: hotstart_read_mode = 0
        integer(int32), allocatable :: hotstart_write_schedule(:)
        character(8) :: input_directory = ''
        character(9) :: output_directory = ''
        character(11) :: hotstart_input_directory = ''
    end type io_settings

    integer(int32), parameter :: max_hru_count = 12

    integer(int32), parameter :: max_subbasin_count = 505

    integer(int32), parameter :: max_muskingum_reach_count = 150

    real(real64), parameter :: gravity = 9.81

contains

    subroutine allocate_io_settings( &
        & data, &
        & timestep_count)

        type(io_settings), intent(inout) :: data
        integer(int32), intent(in) :: timestep_count

        allocate (data%hotstart_write_schedule(timestep_count))
    end subroutine allocate_io_settings

end module configuration_types
