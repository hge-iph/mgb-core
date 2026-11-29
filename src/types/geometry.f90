module geometry_types

    use configuration_types, only: &
        & max_hru_count, &
        & max_subbasin_count, &
        & max_muskingum_reach_count
    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: catchment_geometry
    public :: river_geometry
    public :: allocate_catchment_geometry

    type :: catchment_geometry
        integer(int32)  :: catchment_count = 0
        integer(int32)  :: hru_count = 0
        integer(int32)  :: subbasin_count = 0
        integer(int32)  :: climate_region_count = 0
        integer(int32), allocatable  :: catchment_subbasin(:)
        integer(int32), allocatable  :: downstream_catchment(:)
        real(real32), allocatable  :: longest_reach_slope(:)
        real(real32), allocatable  :: longest_reach_length(:)
        real(real32), allocatable  :: catchment_lon(:)
        real(real32), allocatable  :: catchment_lat(:)
        integer(int32), allocatable  :: climate_region(:)
        real(real32), allocatable  :: catchment_area(:)
        real(real32), allocatable  :: drainage_area(:)
        real(real32), allocatable  :: hru_percentage(:, :)
        integer(int32), allocatable  :: catchment_order(:)
        integer(int32), allocatable  :: catchments_per_subbasin(:)
        character(10), allocatable  :: hru_name(:)
        integer(int32), allocatable  :: subbasin_outlet_catchment(:)
    end type catchment_geometry
    public :: allocate_river_geometry

    type :: river_geometry
        real(real32), allocatable  :: river_width(:)
        real(real32), allocatable  :: river_length(:)
        real(real32), allocatable  :: river_slope(:)
        real(real32), allocatable  :: n_manning(:)
        integer(int32), allocatable  :: floodplain_point_count(:)
        integer(int32), allocatable  :: floodplain_bottom_elevation(:)
        integer(int32), allocatable  :: floodplain_elevation(:, :)
        real(real64), allocatable  :: floodplain_area(:, :)
        real(real64), allocatable  :: bankfull_depth(:)
        real(real64), allocatable  :: face_catchment_1(:)
        real(real64), allocatable  :: face_catchment_2(:)
        real(real64), allocatable  :: first_face_elevation(:)
        real(real64), allocatable  :: second_face_elevation(:)
        real(real64), allocatable  :: face_distance(:)
        integer(int32)  :: face_count = 0
    end type river_geometry


contains

    subroutine allocate_catchment_geometry( &
        & data, &
        & catchment_count, &
        & hru_count, &
        & subbasin_count)

        type(catchment_geometry), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count
        integer(int32), intent(in) :: hru_count
        integer(int32), intent(in) :: subbasin_count

        allocate (data%catchments_per_subbasin(subbasin_count))
        allocate (data%hru_name(max_hru_count))
        allocate (data%subbasin_outlet_catchment(subbasin_count))
        allocate (data%catchment_subbasin(catchment_count))
        allocate (data%downstream_catchment(catchment_count))
        allocate (data%longest_reach_slope(catchment_count))
        allocate (data%longest_reach_length(catchment_count))
        allocate (data%catchment_lon(catchment_count))
        allocate (data%catchment_lat(catchment_count))
        allocate (data%climate_region(catchment_count))
        allocate (data%catchment_area(catchment_count))
        allocate (data%drainage_area(catchment_count))
        allocate (data%hru_percentage(catchment_count, hru_count))
        allocate (data%catchment_order(catchment_count))
    end subroutine allocate_catchment_geometry

    subroutine allocate_river_geometry( &
        & data, &
        & catchment_count)

        type(river_geometry), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count

        allocate (data%river_width(catchment_count))
        allocate (data%river_length(catchment_count))
        allocate (data%river_slope(catchment_count))
        allocate (data%n_manning(catchment_count))
        allocate (data%floodplain_point_count(catchment_count))
        allocate (data%floodplain_bottom_elevation(catchment_count))
        allocate (data%floodplain_elevation(100, catchment_count))
        allocate (data%floodplain_area(100, catchment_count))
        allocate (data%bankfull_depth(catchment_count))
        allocate (data%face_catchment_1(catchment_count))
        allocate (data%face_catchment_2(catchment_count))
        allocate (data%first_face_elevation(catchment_count))
        allocate (data%second_face_elevation(catchment_count))
        allocate (data%face_distance(catchment_count))
    end subroutine allocate_river_geometry

end module geometry_types
