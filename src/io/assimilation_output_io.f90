module assimilation_output_io
    use config, only: &
        & assimilation_enabled, &
        & output_directory
    use forcing, only: assimilation_id
    use state, only: &
        & assimilation_requested_volume, &
        & assimilation_accepted_volume, &
        & assimilation_unmet_volume, &
        & assimilation_added_volume, &
        & assimilation_withdrawn_volume
    implicit none
    private
    public :: write_assimilation_fluxes
contains
    subroutine write_assimilation_fluxes( &
        & i_step)
        integer, intent(in) :: i_step
        integer :: output_unit
        integer :: index
        if (assimilation_enabled /= 1) return
        if (i_step == 1) then
            open (newunit=output_unit, file=trim(output_directory)//'assimilation_fluxes.txt', status='replace')
            write (output_unit, '(a)') '# step site_id requested_m3 accepted_m3 unmet_m3 added_m3 withdrawn_m3'
        else
            open (newunit=output_unit, file=trim(output_directory)//'assimilation_fluxes.txt', status='old', position='append')
        end if
        do index = 1, size(assimilation_id)
            write (output_unit, '(i0,1x,a,5(1x,es25.17e3))') i_step, trim(assimilation_id(index)), &
                & assimilation_requested_volume(index), assimilation_accepted_volume(index), assimilation_unmet_volume(index), &
                & assimilation_added_volume(index), assimilation_withdrawn_volume(index)
        end do
        close (output_unit)
    end subroutine write_assimilation_fluxes
end module assimilation_output_io
