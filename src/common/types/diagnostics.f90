module diagnostics_types

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: evapotranspiration_diagnostics
    public :: land_diagnostics
    public :: river_diagnostics
    public :: water_diagnostics
    public :: allocate_water_diagnostics
    public :: reset_river_interval_diagnostics

    ! Accumulators retain real32 assignment rounding in HRU and hydraulic traversal order.
    type :: evapotranspiration_diagnostics
        real(real32), allocatable :: total(:)
        real(real32), allocatable :: interception(:)
        real(real32), allocatable :: soil_vegetation(:)
        real(real32), allocatable :: open_water(:)
        real(real32), allocatable :: water_hru(:)
    end type evapotranspiration_diagnostics

    type :: land_diagnostics
        real(real32), allocatable :: soil_water(:)
        real(real32), allocatable :: soil_saturation(:)
        real(real32), allocatable :: capillary_water(:)
        real(real32), allocatable :: interception_storage(:)
        real(real32), allocatable :: surface_storage_depth(:)
        real(real32), allocatable :: subsurface_storage_depth(:)
        real(real32), allocatable :: groundwater_storage_depth(:)
        real(real32), allocatable :: surface_runoff_depth(:)
        real(real32), allocatable :: subsurface_runoff_depth(:)
        real(real32), allocatable :: groundwater_runoff_depth(:)
    end type land_diagnostics

    type :: river_diagnostics
        real(real64) :: routing_transferred_volume = 0     ! Cumulative MC face transfers [m3].
        real(real64) :: routing_roundoff_volume = 0       ! Signed component reconciliation [m3].
        real(real64) :: routing_absolute_roundoff_volume = 0
        real(real64) :: maximum_routing_roundoff_volume = 0
        ! Accepted transfer magnitudes [m3], reset before either method advances an outer interval.
        real(real64), allocatable :: channel_forward_volume(:)
        real(real64), allocatable :: channel_reverse_volume(:)
        real(real64), allocatable :: lateral_forward_volume(:)
        real(real64), allocatable :: lateral_reverse_volume(:)
        real(real64), allocatable :: requested_volume(:) ! Signed boundary m3 per outer interval.
        real(real64), allocatable :: accepted_volume(:)
        real(real64), allocatable :: unmet_volume(:)     ! Absolute curtailed boundary m3.
        real(real32), allocatable :: incremental_q(:)
        real(real32), allocatable :: groundwater_q(:)
        real(real32), allocatable :: surface_water(:)
    end type river_diagnostics

    type :: water_diagnostics
        type(river_diagnostics) :: river
        type(land_diagnostics) :: land
        type(evapotranspiration_diagnostics) :: et
        real(real64), allocatable :: total_water_storage(:)
        real(real64), allocatable :: evapotranspiration(:, :)
        real(real64), allocatable :: grace_total_water_storage(:)
    end type water_diagnostics

contains

    subroutine reset_river_interval_diagnostics( &
        & data, &
        & catchment_count, &
        & boundary_count, &
        & connection_count)
        type(river_diagnostics), intent(inout) :: data
        integer, intent(in) :: catchment_count
        integer, intent(in) :: boundary_count
        integer, intent(in) :: connection_count

        call reset_volume( &
            & data%channel_forward_volume, &
            & catchment_count)
        call reset_volume( &
            & data%channel_reverse_volume, &
            & catchment_count)
        call reset_volume( &
            & data%lateral_forward_volume, &
            & connection_count)
        call reset_volume( &
            & data%lateral_reverse_volume, &
            & connection_count)
        call reset_volume( &
            & data%requested_volume, &
            & boundary_count)
        call reset_volume( &
            & data%accepted_volume, &
            & boundary_count)
        call reset_volume( &
            & data%unmet_volume, &
            & boundary_count)
    end subroutine reset_river_interval_diagnostics

    subroutine reset_volume( &
        & volume, &
        & count)
        real(real64), allocatable, intent(inout) :: volume(:)
        integer, intent(in) :: count

        if (allocated(volume)) then
            if (size(volume) /= count) deallocate (volume)
        end if
        if (.not. allocated(volume)) allocate (volume(count))
        volume = 0
    end subroutine reset_volume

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
        allocate (data%et%total(catchment_count))
        allocate (data%et%interception(catchment_count))
        allocate (data%et%soil_vegetation(catchment_count))
        allocate (data%et%open_water(catchment_count))
        allocate (data%et%water_hru(catchment_count))
        allocate (data%land%soil_water(catchment_count))
        allocate (data%land%soil_saturation(catchment_count))
        allocate (data%land%capillary_water(catchment_count))
        allocate (data%land%interception_storage(catchment_count))
        allocate (data%land%surface_storage_depth(catchment_count))
        allocate (data%land%subsurface_storage_depth(catchment_count))
        allocate (data%land%groundwater_storage_depth(catchment_count))
        allocate (data%land%surface_runoff_depth(catchment_count))
        allocate (data%land%subsurface_runoff_depth(catchment_count))
        allocate (data%land%groundwater_runoff_depth(catchment_count))
        allocate (data%river%incremental_q(catchment_count))
        allocate (data%river%groundwater_q(catchment_count))
        allocate (data%river%surface_water(catchment_count))
    end subroutine allocate_water_diagnostics

end module diagnostics_types
