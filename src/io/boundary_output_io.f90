module boundary_output_io
    use config, only: &
        & boundaries_enabled, &
        & output_directory
    use forcing, only: boundary_id
    use state, only: &
        & boundary_requested_volume, &
        & boundary_accepted_volume, &
        & boundary_unmet_volume, &
        & boundary_exported_volume, &
        & boundary_imported_volume
    implicit none
    private
    public :: write_boundary_fluxes
contains
    subroutine write_boundary_fluxes( &
        & i_step)
        integer, intent(in) :: i_step
        integer :: output_unit
        integer :: index
        if (boundaries_enabled /= 1) return
        if (i_step == 1) then
            open (newunit=output_unit, file=trim(output_directory)//'boundary_fluxes.txt', status='replace')
            write (output_unit, '(a)') '# step boundary_id requested_m3 accepted_m3 unmet_m3 exported_m3 imported_m3'
        else
            open (newunit=output_unit, file=trim(output_directory)//'boundary_fluxes.txt', status='old', position='append')
        end if
        do index = 1, size(boundary_id)
            write (output_unit, '(i0,1x,a,5(1x,es25.17e3))') i_step, trim(boundary_id(index)), &
                & boundary_requested_volume(index), boundary_accepted_volume(index), boundary_unmet_volume(index), &
                & boundary_exported_volume(index), boundary_imported_volume(index)
        end do
        close (output_unit)
    end subroutine write_boundary_fluxes
end module boundary_output_io
