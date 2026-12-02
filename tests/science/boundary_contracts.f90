program boundary_contracts
    use, intrinsic :: iso_fortran_env, only: &
        & real64
    use river_types, only: &
        & boundary_data, &
        & river_boundary_conditions, &
        & allocate_boundary_conditions, &
        & boundary_discharge, &
        & boundary_stage, &
        & series_constant, &
        & series_instantaneous, &
        & series_interval_mean
    use river_prescribed_boundary, only: &
        & evaluate_boundary_conditions
    use diagnostics_types, only: river_diagnostics
    implicit none
    type(boundary_data) :: data
    type(river_diagnostics) :: diagnostics
    type(river_boundary_conditions) :: conditions
    real(real64) :: partition(6)
    real(real64) :: volume
    integer :: boundary_index
    integer :: i_step

    call allocate_boundary_conditions( &
        & conditions, &
        & 5)
    conditions%discharge_active = .true.
    conditions%stage_active = .true.
    call evaluate_boundary_conditions( &
        & data, &
        & 0._real64, &
        & 1._real64, &
        & conditions, &
        & diagnostics)
    if (any(conditions%discharge_active) .or. any(conditions%stage_active)) &
        & error stop 'Disabled boundaries evaluated unavailable definitions'

    data%enabled = .true.
    allocate (data%definitions(4))
    allocate (data%series(2))
    allocate (diagnostics%requested_volume(4))
    allocate (diagnostics%accepted_volume(4))
    allocate (diagnostics%unmet_volume(4))
    diagnostics%requested_volume = 0
    diagnostics%accepted_volume = 13
    diagnostics%unmet_volume = 17
    do boundary_index = 1, 4
        data%definitions(boundary_index)%catchment = boundary_index
        data%definitions(boundary_index)%condition = boundary_discharge
        data%definitions(boundary_index)%mode = series_constant
    end do
    data%definitions(1)%constant_value = -3
    data%definitions(2)%constant_value = 0
    data%definitions(3)%mode = series_instantaneous
    data%definitions(3)%series_index = 1
    data%definitions(4)%condition = boundary_stage
    data%definitions(4)%mode = series_instantaneous
    data%definitions(4)%series_index = 2
    data%series(1)%time = [0._real64, 1000._real64, 3000._real64, 4000._real64]
    data%series(1)%value = [2._real64, 6._real64, -2._real64, 4._real64]
    data%series(2)%time = [0._real64, 2000._real64, 4000._real64]
    data%series(2)%value = [10._real64, 12._real64, 8._real64]
    call evaluate_boundary_conditions( &
        & data, &
        & 500._real64, &
        & 3500._real64, &
        & conditions, &
        & diagnostics)
    if (.not. all(conditions%discharge_active(1:3))) error stop 'Signed or zero discharge failed activation'
    if (conditions%discharge_active(4) .or. conditions%discharge_active(5)) error stop 'Discharge leaked to another target'
    if (conditions%discharge(1) /= -3 .or. conditions%discharge(2) /= 0) error stop 'Constant discharge changed'
    if (abs(conditions%discharge(3)*3000 - 6250) > 1.e-10_real64) &
        & error stop 'Instantaneous discharge lost volume across knots'
    if (.not. conditions%stage_active(4)) error stop 'Stage boundary failed activation'
    if (count(conditions%stage_active) /= 1) error stop 'Stage leaked to another target'
    if (conditions%stage(4) /= 10.5_real64) error stop 'Stage was not evaluated at substep start'
    if (diagnostics%requested_volume(1) /= -9000 .or. diagnostics%requested_volume(2) /= 0) &
        & error stop 'Constant signed requested volume'
    if (diagnostics%requested_volume(3) /= 6250 .or. diagnostics%requested_volume(4) /= 0) &
        & error stop 'Boundary requested diagnostics'
    if (any(diagnostics%accepted_volume /= 13) .or. any(diagnostics%unmet_volume /= 17)) &
        & error stop 'Evaluator changed accepted-flow diagnostics'

    partition = [0._real64, 125._real64, 1700._real64, 2100._real64, 3300._real64, 4000._real64]
    diagnostics%requested_volume = 0
    volume = 0
    do i_step = 1, size(partition) - 1
        call evaluate_boundary_conditions( &
            & data, &
            & partition(i_step), &
            & partition(i_step + 1), &
            & conditions, &
            & diagnostics)
        volume = volume + conditions%discharge(3)*(partition(i_step + 1) - partition(i_step))
    end do
    if (abs(volume - 9000) > 1.e-10_real64) error stop 'Instantaneous volume depends on CFL partition'
    if (abs(diagnostics%requested_volume(3) - volume) > 1.e-10_real64) error stop 'Requested volume accumulation'

    data%definitions(3)%mode = series_interval_mean
    data%definitions(4)%mode = series_constant
    data%definitions(4)%constant_value = -1
    diagnostics%requested_volume = 0
    volume = 0
    do i_step = 1, size(partition) - 1
        call evaluate_boundary_conditions( &
            & data, &
            & partition(i_step), &
            & partition(i_step + 1), &
            & conditions, &
            & diagnostics)
        volume = volume + conditions%discharge(3)*(partition(i_step + 1) - partition(i_step))
    end do
    if (abs(volume - 12000) > 1.e-10_real64) error stop 'Interval means lost volume at knots'
    if (conditions%stage(4) /= -1) error stop 'Constant external stage changed'
    call evaluate_boundary_conditions( &
        & data, &
        & 1000._real64, &
        & 1100._real64, &
        & conditions, &
        & diagnostics)
    if (conditions%discharge(3) /= 6) error stop 'Interval mean is not left-closed at a knot'
end program boundary_contracts
