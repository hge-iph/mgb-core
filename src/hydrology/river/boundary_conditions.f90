module river_prescribed_boundary

    use, intrinsic :: iso_fortran_env, only: &
        & real64
    use, intrinsic :: ieee_arithmetic, only: &
        & ieee_is_finite
    use river_types, only: &
        & boundary_data, &
        & boundary_definition, &
        & river_boundary_conditions, &
        & boundary_discharge, &
        & boundary_stage, &
        & series_constant
    use diagnostics_types, only: river_diagnostics
    use river_series, only: &
        & series_value, &
        & series_integral
    implicit none
    private
    public :: evaluate_boundary_conditions, boundary_value, boundary_integral

contains

    pure function boundary_value( &
        & data, &
        & index, &
        & time) result(value)
        type(boundary_data), intent(in) :: data
        integer, intent(in) :: index
        real(real64), intent(in) :: time
        real(real64) :: value
        if (data%definitions(index)%mode == series_constant) then
            value = data%definitions(index)%constant_value
        else
            value = series_value(data%series(data%definitions(index)%series_index), time, data%definitions(index)%mode)
        end if
    end function boundary_value

    pure function boundary_integral( &
        & data, &
        & index, &
        & start_time, &
        & end_time) result(volume)
        type(boundary_data), intent(in) :: data
        integer, intent(in) :: index
        real(real64), intent(in) :: start_time
        real(real64), intent(in) :: end_time
        real(real64) :: volume
        if (data%definitions(index)%mode == series_constant) then
            volume = data%definitions(index)%constant_value*(end_time-start_time)
        else
            volume = series_integral(data%series(data%definitions(index)%series_index), start_time, end_time, &
                & data%definitions(index)%mode)
        end if
    end function boundary_integral

    subroutine evaluate_boundary_conditions( &
        & data, &
        & start_time, &
        & end_time, &
        & conditions, &
        & diagnostics)
        type(boundary_data), intent(in) :: data
        real(real64), intent(in) :: start_time ! Seconds relative to simulation start.
        real(real64), intent(in) :: end_time
        type(river_boundary_conditions), intent(inout) :: conditions
        type(river_diagnostics), intent(inout), optional :: diagnostics
        integer :: boundary_index
        integer :: i_catch
        integer :: series_index
        real(real64) :: duration
        real(real64) :: value
        real(real64) :: volume

        associate ( &
            & definitions => data%definitions, &
            & series => data%series, &
            & use_q => conditions%discharge_active, &
            & use_stage => conditions%stage_active, &
            & q => conditions%discharge, &             ! Substep-mean discharge [m3/s].
            & stage => conditions%stage)              ! External downstream stage [m].

            use_q = .false.
            use_stage = .false.
            q = 0
            stage = 0
            if (.not. data%enabled) return
            if (.not. ieee_is_finite(start_time) .or. .not. ieee_is_finite(end_time)) &
                & error stop 'Nonfinite boundary evaluation time'
            if (end_time <= start_time) error stop 'Boundary interval must have positive duration'
            duration = end_time - start_time

            do boundary_index = 1, size(definitions)
                i_catch = definitions(boundary_index)%catchment
                series_index = definitions(boundary_index)%series_index
                select case (definitions(boundary_index)%condition)
                case (boundary_discharge)
                    if (definitions(boundary_index)%mode == series_constant) then
                        volume = definitions(boundary_index)%constant_value*duration
                    else
                        ! Integrating across every crossed knot preserves the requested volume
                        ! when CFL substeps divide an observation interval unevenly.
                        volume = series_integral(series(series_index), start_time, end_time, definitions(boundary_index)%mode)
                    end if
                    use_q(i_catch) = .true.
                    q(i_catch) = volume/duration
                    if (present(diagnostics)) diagnostics%requested_volume(boundary_index) = &
                        & diagnostics%requested_volume(boundary_index) + volume
                case (boundary_stage)
                    if (definitions(boundary_index)%mode == series_constant) then
                        value = definitions(boundary_index)%constant_value
                    else
                        value = series_value(series(series_index), start_time, definitions(boundary_index)%mode)
                    end if
                    use_stage(i_catch) = .true.
                    stage(i_catch) = value
                case default
                    error stop 'Unknown boundary condition'
                end select
            end do
        end associate
    end subroutine evaluate_boundary_conditions

end module river_prescribed_boundary
