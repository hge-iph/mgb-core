module linear_stores

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: release_linear_stores

contains

    subroutine release_linear_stores( &
        & routing_mode, &
        & dt, &
        & q_cap_acc, &
        & tk_bas, &
        & tk_int, &
        & tk_sup, &
        & v_bas, &
        & v_int, &
        & v_sup, &
        & q_bas, &
        & q_int, &
        & q_sup)
        integer(int32), intent(in) :: routing_mode
        real(real32), intent(in) :: dt
        real(real64), intent(in) :: q_cap_acc
        real(real64), intent(in) :: tk_bas
        real(real64), intent(in) :: tk_int
        real(real64), intent(in) :: tk_sup
        real(real64), intent(inout) :: v_bas
        real(real64), intent(inout) :: v_int
        real(real64), intent(inout) :: v_sup
        real(real64), intent(out) :: q_bas
        real(real64), intent(out) :: q_int
        real(real64), intent(out) :: q_sup
        real(real64) :: v_bas_next
        real(real64) :: v_int_next
        real(real64) :: v_sup_next

        if (v_bas - q_cap_acc*dt < 0.0) then
            write (*, *) 'Capillarity very high! Vbas went dry. Please check CAP and WC.'
        end if
        v_bas = max(v_bas - q_cap_acc*dt, 0.0)
        q_bas = v_bas/tk_bas
        q_int = v_int/tk_int
        q_sup = v_sup/tk_sup
        v_bas_next = v_bas - q_bas*dt
        v_int_next = v_int - q_int*dt
        v_sup_next = v_sup - q_sup*dt
        ! Assume that surface reservoir can have negative volumes to address floodplain
        ! evaporation
        if (routing_mode == 0) then
            if (v_sup_next .lt. 0.0) then
                !surface
                q_sup = v_sup/(dt)
                v_sup = 0.0
            else
                v_sup = v_sup_next
            end if
        else

            if (v_sup < 0.0) then
                ! Negative discharge is instantly taken in next time interval, without phase shift
                q_sup = v_sup/(dt)
                v_sup = 0.0
            elseif (v_sup_next < 0.0) then
                q_sup = v_sup/(dt)
                v_sup = 0.0
            else
                v_sup = v_sup_next
            end if

        end if

        if (v_int_next .lt. 0.0) then
            !sub-surface
            q_int = v_int/(dt)
            v_int = 0.0
        else
            v_int = v_int_next
        end if
        if (v_bas_next .lt. 0.0) then
            !groundwater
            q_bas = v_bas/(dt)
            v_bas = 0.0
        else
            v_bas = v_bas_next
        end if
    end subroutine release_linear_stores

end module linear_stores
