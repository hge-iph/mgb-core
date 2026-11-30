module boundary_output_io

    use configuration_types, only: &
        & io_settings
    use river_types, only: &
        & boundary_data
    use diagnostics_types, only: river_diagnostics
    implicit none
    private
    public :: write_boundary_fluxes

contains

    subroutine write_boundary_fluxes( &
        & io, &
        & data, &
        & diagnostics, &
        & i_step)
        type(io_settings), intent(in) :: io
        type(boundary_data), intent(in) :: data
        type(river_diagnostics), intent(in) :: diagnostics
        integer, intent(in) :: i_step
        integer :: output_unit
        integer :: index

        if (.not. data%enabled) return
        if (i_step == 1) then
            open (newunit=output_unit, file=trim(io%output_directory)//'boundary_fluxes.txt', status='replace')
            write (output_unit, '(a)') '# step boundary_id requested_m3 accepted_m3 unmet_m3'
        else
            open (newunit=output_unit, file=trim(io%output_directory)//'boundary_fluxes.txt', &
                & status='old', position='append')
        end if
        do index = 1, size(data%definitions)
            write (output_unit, '(i0,1x,a,3(1x,es25.17e3))') i_step, trim(data%definitions(index)%id), &
                & diagnostics%requested_volume(index), diagnostics%accepted_volume(index), diagnostics%unmet_volume(index)
        end do
        close (output_unit)
    end subroutine write_boundary_fluxes

end module boundary_output_io
