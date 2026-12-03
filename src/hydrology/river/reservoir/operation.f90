module reservoirs

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: initialize_reservoir_state, apply_reservoir_release, apply_reservoir_limit
    public :: prepare_reservoir_routing, initialize_reservoir_series

contains

    subroutine initialize_reservoir_state
        use parameters, only: reservoir_index_by_catchment

        reservoir_index_by_catchment = 0
    end subroutine initialize_reservoir_state

    subroutine prepare_reservoir_routing( &
        & simulated, &
        & disable_floodplain, &
        & lake_count, &
        & lake_catchments)
        use config, only: &
            & catchment_count, &
            & reservoir_count
        use attributes, only: &
            & floodplain_elevation, &
            & floodplain_point_count
        use parameters, only: &
            & area_table, &
            & reservoir_index_by_catchment, &
            & routing_downstream_catchment, &
            & stage_table, &
            & upstream_topology, &
            & volume_table
        integer(int32), intent(in) :: simulated(reservoir_count)
        integer(int32), intent(in) :: disable_floodplain(reservoir_count)
        integer(int32), intent(in) :: lake_count(reservoir_count)
        integer(int32), intent(in) :: lake_catchments(catchment_count, reservoir_count)
        integer(int32) :: reservoir_index
        integer(int32) :: i_catch
        integer(int32) :: upstream_count
        integer(int32) :: lake_list_index
        integer(int32) :: floodplain_point_index
        integer(int32) :: elevation_lower
        integer(int32) :: elevation_upper
        real(real32) :: elevation_increment
        real(real32) :: incremental_volume
        real(real64) :: lake_volume_increment
        real(real64) :: previous_volume

        do reservoir_index = 1, reservoir_count
            if (lake_count(reservoir_index) == 0) cycle
            ! The first listed catchment contains the dam.
            i_catch = lake_catchments(1, reservoir_index)
            if (simulated(reservoir_index) > 0) then
                reservoir_index_by_catchment(i_catch) = reservoir_index

                ! Terminate the reservoir catchment and its direct upstream links.
                upstream_count = upstream_topology(i_catch, 1)
                if (upstream_count > 0) then
                    do lake_list_index = 1, upstream_count
                        routing_downstream_catchment(upstream_topology(i_catch, 1 + lake_list_index)) = -2
                    end do
                end if
                routing_downstream_catchment(i_catch) = -2
            end if

        end do

        do reservoir_index = 1, reservoir_count
            if (disable_floodplain(reservoir_index) <= 0) cycle
            do lake_list_index = 1, lake_count(reservoir_index)
                i_catch = lake_catchments(lake_list_index, reservoir_index)
                area_table(3, i_catch) = area_table(2, i_catch)
                lake_volume_increment = area_table(3, i_catch)*(stage_table(3, i_catch) - stage_table(2, i_catch))*1000000.0
                volume_table(3, i_catch) = volume_table(2, i_catch) + lake_volume_increment

                ! Extend the constant-area table through all floodplain elevations.
                do floodplain_point_index = 1, floodplain_point_count(i_catch) - 1
                    area_table(floodplain_point_index + 3, i_catch) = area_table(2, i_catch)
                    ! Retain integer elevations and single-precision increments from the original calculation.
                    elevation_lower = floodplain_elevation(floodplain_point_index, i_catch)
                    elevation_upper = floodplain_elevation(floodplain_point_index + 1, i_catch)
                    previous_volume = volume_table(floodplain_point_index + 2, i_catch)
                    elevation_increment = elevation_upper - elevation_lower
                    incremental_volume = elevation_increment*1000000.0*area_table(2, i_catch)
                    volume_table(floodplain_point_index + 3, i_catch) = previous_volume + incremental_volume
                end do

            end do
        end do
    end subroutine prepare_reservoir_routing

    subroutine initialize_reservoir_series
        use config, only: &
            & catchment_count, &
            & timestep_count
        use forcing, only: reservoir_outflow
        use parameters, only: &
            & reservoir_index_by_catchment, &
            & reservoir_start_timestep
        integer(int32) :: i_catch
        integer(int32) :: reservoir_index
        integer(int32) :: i_step

        ! Find the first available outflow for each simulated reservoir.
        reservoir_start_timestep = 1
        do i_catch = 1, catchment_count
            if (reservoir_index_by_catchment(i_catch) > 0) then
                reservoir_index = reservoir_index_by_catchment(i_catch)
                do i_step = 1, timestep_count
                    if (reservoir_outflow(i_step, reservoir_index) > 0) then
                        reservoir_start_timestep(i_catch) = i_step
                        exit
                    end if
                end do
            end if
        end do
    end subroutine initialize_reservoir_series

    subroutine apply_reservoir_release( &
        & i_catch, &
        & i_step, &
        & elapsed, &
        & duration, &
        & discharge)
        use config, only: &
            & prescribed_release_method, &
            & reservoir_method
        use forcing, only: reservoir_outflow
        use parameters, only: reservoir_index_by_catchment
        use state, only: previous_outer_discharge
        use prescribed_release, only: interpolate_release
        integer(int32), intent(in) :: i_catch
        integer(int32), intent(in) :: i_step
        real(real64), intent(in) :: elapsed
        real(real64), intent(in) :: duration
        real(real64), intent(inout) :: discharge
        integer(int32) :: i_res

        i_res = reservoir_index_by_catchment(i_catch)
        if (i_res <= 0) return
        select case (reservoir_method)
        case (prescribed_release_method)
            if (reservoir_outflow(i_step, i_res) > -0.01) then
                discharge = interpolate_release(previous_outer_discharge(i_catch), reservoir_outflow(i_step, i_res), &
                    & elapsed, duration)
            end if
        case default
            error stop 'Unknown reservoir method'
        end select
    end subroutine apply_reservoir_release

    subroutine apply_reservoir_limit( &
        & i_catch, &
        & i_step, &
        & volume)
        use config, only: &
            & prescribed_release_method, &
            & reservoir_method
        use parameters, only: &
            & reservoir_index_by_catchment, &
            & reservoir_start_timestep, &
            & volume_table
        use prescribed_release, only: limit_storage
        integer(int32), intent(in) :: i_catch
        integer(int32), intent(in) :: i_step
        real(real64), intent(inout) :: volume

        if (reservoir_index_by_catchment(i_catch) <= 0) return
        select case (reservoir_method)
        case (prescribed_release_method)
            if (i_step >= reservoir_start_timestep(i_catch)) volume = limit_storage(volume, volume_table(2, i_catch))
        case default
            error stop 'Unknown reservoir method'
        end select
    end subroutine apply_reservoir_limit

end module reservoirs
