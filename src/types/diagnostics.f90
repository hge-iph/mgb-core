module diagnostics_types

    use configuration_types, only: &
        & max_hru_count, &
        & max_subbasin_count, &
        & max_muskingum_reach_count
    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: water_diagnostics
    public :: output_buffers
    public :: allocate_water_diagnostics

    type :: water_diagnostics
        real(real64), allocatable  :: total_water_storage(:)
        real(real64), allocatable  :: evapotranspiration(:, :)
        real(real64), allocatable  :: grace_total_water_storage(:)
    end type water_diagnostics
    public :: allocate_output_buffers

    type :: output_buffers
        real(real32), allocatable  :: q_river_output(:)
        real(real32), allocatable  :: water_surface_elevation_output(:)
        real(real32), allocatable  :: total_water_storage_output(:)
        real(real32), allocatable  :: flooded_area_output(:)
        real(real32), allocatable  :: hand_output(:)
        real(real32), allocatable  :: incremental_q_output(:)
        real(real32), allocatable  :: et_output(:)
        real(real32), allocatable  :: groundwater_q_output(:)
        real(real32), allocatable  :: soil_saturation_output(:)
        real(real32), allocatable  :: interception_et_output(:)
        real(real32), allocatable  :: soil_vegetation_et_output(:)
        real(real32), allocatable  :: open_water_et_output(:)
        real(real32), allocatable  :: water_hru_et_output(:)
        real(real32), allocatable  :: potential_open_water_et_output(:)
        real(real32), allocatable  :: soil_water_output(:)
        real(real32), allocatable  :: capillary_water_output(:)
        real(real32), allocatable  :: interception_storage_output(:)
        real(real32), allocatable  :: surface_storage_depth_output(:)
        real(real32), allocatable  :: subsurface_storage_depth_output(:)
        real(real32), allocatable  :: groundwater_storage_depth_output(:)
        real(real32), allocatable  :: surface_runoff_depth_output(:)
        real(real32), allocatable  :: subsurface_runoff_depth_output(:)
        real(real32), allocatable  :: groundwater_runoff_depth_output(:)
        real(real32), allocatable  :: surface_water_output(:)
        real(real32), allocatable  :: catchment_q_output(:)
    end type output_buffers


contains

    subroutine allocate_water_diagnostics( &
        & data, &
        & catchment_count, &
        & hru_count)

        type(water_diagnostics), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count
        integer(int32), intent(in) :: hru_count

        allocate (data%total_water_storage(catchment_count))
        allocate (data%evapotranspiration(catchment_count, hru_count))
        allocate (data%grace_total_water_storage(catchment_count))
    end subroutine allocate_water_diagnostics

    subroutine allocate_output_buffers( &
        & data, &
        & catchment_count)

        type(output_buffers), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count

        allocate (data%q_river_output(catchment_count))
        allocate (data%water_surface_elevation_output(catchment_count))
        allocate (data%flooded_area_output(catchment_count))
        allocate (data%total_water_storage_output(catchment_count))
        allocate (data%hand_output(catchment_count))
        allocate (data%incremental_q_output(catchment_count))
        allocate (data%et_output(catchment_count))
        allocate (data%interception_et_output(catchment_count))
        allocate (data%water_hru_et_output(catchment_count))
        allocate (data%soil_vegetation_et_output(catchment_count))
        allocate (data%open_water_et_output(catchment_count))
        allocate (data%potential_open_water_et_output(catchment_count))
        allocate (data%soil_water_output(catchment_count))
        allocate (data%interception_storage_output(catchment_count))
        allocate (data%capillary_water_output(catchment_count))
        allocate (data%groundwater_storage_depth_output(catchment_count))
        allocate (data%surface_storage_depth_output(catchment_count))
        allocate (data%subsurface_storage_depth_output(catchment_count))
        allocate (data%groundwater_runoff_depth_output(catchment_count))
        allocate (data%surface_runoff_depth_output(catchment_count))
        allocate (data%subsurface_runoff_depth_output(catchment_count))
        allocate (data%catchment_q_output(catchment_count))
        allocate (data%surface_water_output(catchment_count))
        allocate (data%groundwater_q_output(catchment_count))
        allocate (data%soil_saturation_output(catchment_count))
    end subroutine allocate_output_buffers

end module diagnostics_types
