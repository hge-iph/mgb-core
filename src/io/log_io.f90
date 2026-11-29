module log_io

    implicit none
    private
    public :: open_model_log, close_model_log

contains

    subroutine open_model_log( &
        & io)

        use configuration_types, only: &
            & io_settings
        use file_units, only: &
            & io_unit_log

        implicit none

        type(io_settings), intent(in) :: io

        associate ( &
            & out_dir => io%output_directory)

            open (io_unit_log, file=out_dir//'model.log', status='UNKNOWN')
        end associate
    end subroutine open_model_log

    subroutine close_model_log

        use file_units, only: &
            & io_unit_log

        implicit none

        close (io_unit_log)
    end subroutine close_model_log

end module log_io
