module reservoir_types

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: reservoir_data
    public :: allocate_reservoir_data

    integer(int32), parameter, public :: prescribed_release_method = 1

    type :: reservoir_data
        integer(int32) :: method = prescribed_release_method
        integer(int32) :: reservoir_count = 0
        integer(int32) :: reservoir_substitution_enabled = 0
        integer(int32), allocatable :: active_catchments(:)
        integer(int32), allocatable :: reservoir_index_by_catchment(:)
        integer(int32), allocatable :: reservoir_start_timestep(:)
        real(real64), allocatable :: reservoir_outflow(:, :)
    end type reservoir_data

contains

    subroutine allocate_reservoir_data( &
        & data, &
        & catchment_count)

        type(reservoir_data), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count

        allocate (data%reservoir_index_by_catchment(catchment_count))
        allocate (data%reservoir_start_timestep(catchment_count))
    end subroutine allocate_reservoir_data

end module reservoir_types
