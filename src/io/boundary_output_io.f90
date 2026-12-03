module boundary_output_io
    use config, only: &
        & boundaries_enabled, &
        & output_directory
    use forcing, only: &
        & boundary_id, &
        & boundary_catchment, &
        & outlet_index
    use state, only: &
        & added_volume, &
        & withdrawn_volume, &
        & accepted_volume, &
        & requested_volume, &
        & unmet_volume
    implicit none
    private
    public :: write_boundary_fluxes

contains
    subroutine write_boundary_fluxes( &
        & i_step)
        integer, intent(in) :: i_step
        integer :: output_unit
        integer :: outlet_unit
        integer :: index

        if (boundaries_enabled /= 1) return
        if (i_step == 1) then
            open (newunit=output_unit, file=trim(output_directory)//'boundary_fluxes.txt', status='replace')
            write (output_unit, '(a)') '# step boundary_id requested_m3 accepted_m3 unmet_m3 added_m3 withdrawn_m3'
        else
            open (newunit=output_unit, file=trim(output_directory)//'boundary_fluxes.txt', &
                & status='old', position='append')
        end if
        if (any(outlet_index /= 0)) then
            if (i_step == 1) then
                open (newunit=outlet_unit,file=trim(output_directory)//'outlet_fluxes.txt',status='replace')
                write (outlet_unit,'(a)') '# step boundary_id requested_m3 accepted_m3 unmet_m3 exported_m3 imported_m3'
            else
                open (newunit=outlet_unit,file=trim(output_directory)//'outlet_fluxes.txt',status='old',position='append')
            end if
        end if
        do index = 1, size(boundary_id)
            if (outlet_index(boundary_catchment(index)) == index) then
                write (outlet_unit, '(i0,1x,a,5(1x,es25.17e3))') i_step, trim(boundary_id(index)), &
                    & requested_volume(index), accepted_volume(index), unmet_volume(index), &
                    & added_volume(index), withdrawn_volume(index)
                cycle
            end if
            write (output_unit, '(i0,1x,a,5(1x,es25.17e3))') i_step, trim(boundary_id(index)), &
                & requested_volume(index), accepted_volume(index), unmet_volume(index), &
                & added_volume(index), withdrawn_volume(index)
        end do
        if (any(outlet_index /= 0)) close (outlet_unit)
        close (output_unit)
    end subroutine write_boundary_fluxes

end module boundary_output_io
