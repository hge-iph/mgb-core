module reservoir_operation

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    use reservoir_types, only: &
        & reservoir_data, &
        & prescribed_release_method
    use river_types, only: &
        & reservoir_boundary
    implicit none
    private
    public :: prepare_reservoir_coupling
    public :: initialize_reservoir_mapping
    public :: prepare_reservoir_constraints
    public :: compute_reservoir_releases

contains

    subroutine prepare_reservoir_coupling( &
        & data, &
        & catchment_subbasin, &
        & first_subbasin, &
        & last_subbasin, &
        & boundary)
        type(reservoir_data), intent(inout) :: data
        integer(int32), intent(in) :: catchment_subbasin(:)
        integer(int32), intent(in) :: first_subbasin
        integer(int32), intent(in) :: last_subbasin
        type(reservoir_boundary), intent(inout) :: boundary
        integer(int32) :: i_catch
        integer(int32) :: active_count
        integer(int32) :: i_active

        ! Prepare the same active domain used by both hydraulic phases, once per run.
        associate ( &
            & res_of_catch => data%reservoir_index_by_catchment, &
            & use_release => boundary%release_active, &
            & use_v_limit => boundary%storage_limit_active)

            active_count = 0
            do i_catch = 1, size(catchment_subbasin)
                if (res_of_catch(i_catch) <= 0) cycle
                if (catchment_subbasin(i_catch) < first_subbasin .or. catchment_subbasin(i_catch) > last_subbasin) cycle
                active_count = active_count + 1
            end do
            if (allocated(data%active_catchments)) deallocate (data%active_catchments)
            allocate (data%active_catchments(active_count))
            i_active = 0
            do i_catch = 1, size(catchment_subbasin)
                if (res_of_catch(i_catch) <= 0) cycle
                if (catchment_subbasin(i_catch) < first_subbasin .or. catchment_subbasin(i_catch) > last_subbasin) cycle
                i_active = i_active + 1
                data%active_catchments(i_active) = i_catch
            end do
            use_release = .false.
            use_v_limit = .false.
        end associate
    end subroutine prepare_reservoir_coupling

    subroutine initialize_reservoir_mapping( &
        & reservoir_inputs)
        use reservoir_types, only: &
            & reservoir_data

        implicit none

        type(reservoir_data), intent(inout) :: reservoir_inputs

        associate ( &
            & res_of_catch => reservoir_inputs%reservoir_index_by_catchment)

            res_of_catch = 0
        end associate
    end subroutine initialize_reservoir_mapping

    subroutine prepare_reservoir_constraints( &
        & data, &
        & volume_table, &
        & i_step, &
        & boundary)
        use reservoir_prescribed_release, only: &
            & prepare_prescribed_storage_constraints
        type(reservoir_data), intent(in) :: data
        real(real64), intent(in) :: volume_table(:, :)
        integer(int32), intent(in) :: i_step
        type(reservoir_boundary), intent(inout) :: boundary
        associate ( &
            & method => data%method)

            select case (method)
            case (prescribed_release_method)
                call prepare_prescribed_storage_constraints( &
                    & data, &
                    & volume_table, &
                    & i_step, &
                    & boundary)
            case default
                error stop 'Unknown reservoir method'
            end select
        end associate
    end subroutine prepare_reservoir_constraints

    subroutine compute_reservoir_releases( &
        & data, &
        & previous_discharge, &
        & i_step, &
        & elapsed, &
        & duration, &
        & boundary)
        use reservoir_prescribed_release, only: &
            & interpolate_prescribed_release
        type(reservoir_data), intent(in) :: data
        real(real32), intent(in) :: previous_discharge(:)
        integer(int32), intent(in) :: i_step
        real(real64), intent(in) :: elapsed
        real(real64), intent(in) :: duration
        type(reservoir_boundary), intent(inout) :: boundary
        integer(int32) :: i_catch
        integer(int32) :: i_res
        integer(int32) :: i_active

        associate ( &
            & method => data%method, &
            & res_catch => data%active_catchments, &
            & res_of_catch => data%reservoir_index_by_catchment, &
            & use_release => boundary%release_active, &
            & q_release => boundary%requested_release)    ! requested release [m3/s]

            select case (method)
            case (prescribed_release_method)
                do i_active = 1, size(res_catch)
                    i_catch = res_catch(i_active)
                    use_release(i_catch) = .false.
                    i_res = res_of_catch(i_catch)
                    if (i_res <= 0) cycle
                    ! Outflow storage exists only for enabled reservoir forcing.
                    if (data%reservoir_outflow(i_step, i_res) > -0.01) then
                        use_release(i_catch) = .true.
                        q_release(i_catch) = interpolate_prescribed_release(previous_discharge(i_catch), &
                            & data%reservoir_outflow(i_step, i_res), elapsed, duration)
                    end if
                end do
            case default
                error stop 'Unknown reservoir method'
            end select
        end associate
    end subroutine compute_reservoir_releases

end module reservoir_operation
