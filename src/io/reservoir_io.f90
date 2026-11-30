module reservoir_io

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: read_substitution_flows

contains

    subroutine read_substitution_flows( &
        & settings, &
        & io, &
        & boundaries)

        use configuration_types, only: &
            & run_settings, &
            & io_settings, &
            & max_subbasin_count
        use river_types, only: &
            & river_boundaries
        use file_units, only: &
            & io_unit_substitution_flow

        implicit none

        type(run_settings), intent(in) :: settings
        type(io_settings), intent(in) :: io
        type(river_boundaries), intent(inout) :: boundaries

        character(10) :: header_fields(max_subbasin_count)
        integer(int32) :: input_year
        integer(int32) :: input_month
        integer(int32) :: i_subst
        integer(int32) :: input_day
        integer(int32) :: i_step

        associate ( &
            & in_dir => io%input_directory, &
            & n_subst => boundaries%substitution_count, &    ! substitution count [1]
            & q_subst => boundaries%substituted_q, &         ! substituted discharge [m3/s]
            & n_steps => settings%timestep_count)    ! timestep count [1]

            open (io_unit_substitution_flow, file=in_dir//'substitution_flows.txt', status='OLD')
            read (io_unit_substitution_flow, 701) (header_fields(i_subst), i_subst=1, n_subst)

            do i_step = 1, n_steps
                read (io_unit_substitution_flow, *) input_year, input_month, input_day, (q_subst(i_subst, i_step), &
                    & i_subst=1, n_subst)
            end do

            close (io_unit_substitution_flow)
701 format(20a10)
        end associate
    end subroutine read_substitution_flows

end module reservoir_io
