module reservoir_io

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: read_substitution_flows, read_reservoir_configuration, read_reservoir_outflows

contains

    subroutine read_substitution_flows
        use config, only: &
            & header_fields, &
            & input_directory, &
            & substitution_count, &
            & io_unit_substitution_flow, &
            & timestep_count
        use forcing, only: substituted_q

        implicit none
        integer(int32) :: input_year
        integer(int32) :: input_month
        integer(int32) :: i_subst
        integer(int32) :: input_day
        integer(int32) :: i_step

        open (io_unit_substitution_flow, file=input_directory//'substitution_flows.txt', status='OLD')
        read (io_unit_substitution_flow, 701) (header_fields(i_subst), i_subst=1, substitution_count)

        do i_step = 1, timestep_count
            read (io_unit_substitution_flow, *) input_year, input_month, input_day, (substituted_q(i_subst, i_step), &
                & i_subst=1, substitution_count)
        end do

        close (io_unit_substitution_flow)
701     format(20a10)
        return

    end subroutine read_substitution_flows

    subroutine read_reservoir_configuration( &
        & simulated, &
        & disable_floodplain, &
        & lake_count, &
        & lake_catchments)
        use config, only: &
            & catchment_count, &
            & input_directory, &
            & reservoir_count
        integer(int32), intent(out) :: simulated(reservoir_count)
        integer(int32), intent(out) :: disable_floodplain(reservoir_count)
        integer(int32), intent(out) :: lake_count(reservoir_count)
        integer(int32), intent(out) :: lake_catchments(catchment_count, reservoir_count)
        integer(int32), parameter :: reservoir_input_unit = 159
        integer(int32) :: reservoir_index
        integer(int32) :: ignored_reservoir_code
        character(len=15) :: reservoir_name

        lake_catchments = 0
        open (reservoir_input_unit, file=input_directory//'reservoir_config.txt', status='old', action='read')
        do reservoir_index = 1, reservoir_count
            ! Check the variable-length record before reading its catchment list.
            read (reservoir_input_unit, *) reservoir_name, ignored_reservoir_code, &
                & simulated(reservoir_index), disable_floodplain(reservoir_index), lake_count(reservoir_index)
            if (lake_count(reservoir_index) < 0 .or. lake_count(reservoir_index) > catchment_count) &
                & error stop 'Reservoir catchment count is outside the input dimensions'
            backspace (reservoir_input_unit)
            read (reservoir_input_unit, *) reservoir_name, ignored_reservoir_code, &
                & simulated(reservoir_index), disable_floodplain(reservoir_index), lake_count(reservoir_index), &
                & lake_catchments(1:lake_count(reservoir_index), reservoir_index)
            if (any(lake_catchments(1:lake_count(reservoir_index), reservoir_index) < 1) .or. &
                & any(lake_catchments(1:lake_count(reservoir_index), reservoir_index) > catchment_count)) &
                & error stop 'Reservoir catchment index is outside the input dimensions'
        end do
        close (reservoir_input_unit)
    end subroutine read_reservoir_configuration

    subroutine read_reservoir_outflows
        use date_time, only: calculate_integer_julian_day
        use config, only: &
            & input_directory, &
            & timestep_count
        use forcing, only: reservoir_outflow
        use state, only: &
            & day, &
            & month, &
            & year
        integer(int32), parameter :: reservoir_input_unit = 159
        integer(int32) :: data_year
        integer(int32) :: data_month
        integer(int32) :: data_day
        integer(int32) :: simulation_julian_day
        integer(int32) :: data_julian_day
        integer(int32) :: skipped_outflow_timesteps
        integer(int32) :: first_outflow_timestep
        integer(int32) :: i_step

        ! Read the first observation date to align the series with the simulation.
        open (reservoir_input_unit, file=input_directory//'reservoir_outflow.txt')
        read (reservoir_input_unit, *) data_year, data_month, data_day
        close (reservoir_input_unit)

        simulation_julian_day = calculate_integer_julian_day(year, month, day)
        data_julian_day = calculate_integer_julian_day(data_year, data_month, data_day)
        skipped_outflow_timesteps = simulation_julian_day - data_julian_day

        first_outflow_timestep = 1
        if (skipped_outflow_timesteps < 0) then
            ! Simulation begins before observations.
            first_outflow_timestep = 1 - skipped_outflow_timesteps
            skipped_outflow_timesteps = 0
        end if

        open (reservoir_input_unit, file=input_directory//'reservoir_outflow.txt')

        ! Skip observations before the simulation period.
        do i_step = 1, skipped_outflow_timesteps
            read (reservoir_input_unit, *)
        end do

        do i_step = first_outflow_timestep, timestep_count
            read (reservoir_input_unit, *) data_year, data_month, data_day, &
                & reservoir_outflow(i_step, :)
        end do

        close (reservoir_input_unit)

    end subroutine read_reservoir_outflows

end module reservoir_io
