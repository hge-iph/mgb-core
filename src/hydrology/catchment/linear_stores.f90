module catchment_linear_stores

    use, intrinsic :: iso_fortran_env, only: int32, real64
    implicit none
    private
    public :: calculate_catchment_time_of_concentration
    public :: update_catchment_routing

contains

    subroutine calculate_catchment_time_of_concentration( &
        & basin, &
        & catchment_coefficients)

        use geometry_types, only: &
            & catchment_geometry
        use land_types, only: &
            & catchment_parameters

        implicit none

        type(catchment_geometry), intent(in) :: basin
        type(catchment_parameters), intent(inout) :: catchment_coefficients

        integer(int32) :: i_catch    ! catchment index [1]
        real(real64) :: l_reach      ! longest reach length [km]
        real(real64) :: dh           ! reach elevation difference [m]

        associate ( &
            & n_catch => basin%catchment_count, &        ! catchment count [1]
            & l_main => basin%longest_reach_length, &    ! longest reach length [km]
            & s_main => basin%longest_reach_slope, &     ! longest reach slope [m/km]
            & t_conc => catchment_coefficients%time_of_concentration)    ! time of concentration [s]

            do i_catch = 1, n_catch
                l_reach = l_main(i_catch)
                dh = s_main(i_catch)*l_main(i_catch)
                t_conc(i_catch) = 3600.*((0.868*l_reach**3.0)/dh)**0.385
            end do
        end associate
    end subroutine calculate_catchment_time_of_concentration

    subroutine update_catchment_routing( &
        & settings, &
        & catchment_coefficients, &
        & stores, &
        & exchange, &
        & routing_method, &
        & i_catch, &
        & i_sub)
        use configuration_types, only: &
            & run_settings
        use land_types, only: &
            & catchment_parameters, &
            & catchment_state
        use river_types, only: &
            & land_river_exchange
        type(run_settings), intent(in) :: settings
        type(catchment_parameters), intent(in) :: catchment_coefficients
        type(catchment_state), intent(inout) :: stores
        type(land_river_exchange), intent(inout) :: exchange
        integer(int32), intent(in) :: routing_method
        integer(int32), intent(in) :: i_catch
        integer(int32), intent(in) :: i_sub
        real(real64) :: tk_bas        ! groundwater-reservoir delay [s]
        real(real64) :: tk_int        ! subsurface-reservoir delay [s]
        real(real64) :: tk_sup        ! surface-reservoir delay [s]
        real(real64) :: v_bas_next    ! next groundwater volume [m3]
        real(real64) :: v_int_next    ! next subsurface volume [m3]
        real(real64) :: v_sup_next    ! next surface volume [m3]

        ! Qualified timestep references retain the validated ifx output bytes.
        associate ( &
            & k_bas_route => catchment_coefficients%groundwater_routing_coefficient, &    ! groundwater routing coefficient [h]
            & k_int_route => catchment_coefficients%subsurface_routing_coefficient, &     ! subsurface routing coefficient [1]
            & t_conc => catchment_coefficients%time_of_concentration, &                   ! time of concentration [s]
            & k_sup_route => catchment_coefficients%surface_routing_coefficient, &        ! surface routing coefficient [1]
            & q_bas => exchange%groundwater_q, &    ! groundwater discharge [m3/s]
            & q_int => exchange%subsurface_q, &     ! subsurface discharge [m3/s]
            & q_sup => exchange%surface_q, &        ! surface discharge [m3/s]
            & v_bas => stores%groundwater_storage, &    ! groundwater storage [m3]
            & v_int => stores%subsurface_storage, &     ! subsurface storage [m3]
            & v_sup => stores%surface_storage)          ! surface storage [m3]

            ! Groundwater delay is supplied in hours; the other delays scale the
            ! catchment time of concentration, which is already in seconds.
            tk_bas = k_bas_route(i_sub)*3600.
            tk_int = k_int_route(i_sub)*t_conc(i_catch)
            tk_sup = k_sup_route(i_sub)*t_conc(i_catch)
            q_bas(i_catch) = v_bas(i_catch)/tk_bas
            q_int(i_catch) = v_int(i_catch)/tk_int
            q_sup(i_catch) = v_sup(i_catch)/tk_sup

            v_bas_next = v_bas(i_catch) - q_bas(i_catch)*settings%model_timestep
            v_int_next = v_int(i_catch) - q_int(i_catch)*settings%model_timestep
            v_sup_next = v_sup(i_catch) - q_sup(i_catch)*settings%model_timestep

            ! Inertial routing carries a floodplain-evaporation deficit into the
            ! next interval through the surface reservoir.
            if (routing_method == 0) then
                if (v_sup_next .lt. 0.0) then
                    q_sup(i_catch) = v_sup(i_catch)/(settings%model_timestep)
                    v_sup(i_catch) = 0.0
                else
                    v_sup(i_catch) = v_sup_next
                end if
            else

                if (v_sup(i_catch) < 0.0) then
                    ! Negative discharge is instantly taken in next time interval, without phase shift
                    q_sup(i_catch) = v_sup(i_catch)/(settings%model_timestep)
                    v_sup(i_catch) = 0.0
                elseif (v_sup_next < 0.0) then
                    q_sup(i_catch) = v_sup(i_catch)/(settings%model_timestep)
                    v_sup(i_catch) = 0.0
                else
                    v_sup(i_catch) = v_sup_next
                end if

            end if

            if (v_int_next .lt. 0.0) then
                q_int(i_catch) = v_int(i_catch)/(settings%model_timestep)
                v_int(i_catch) = 0.0
            else
                v_int(i_catch) = v_int_next
            end if
            if (v_bas_next .lt. 0.0) then
                q_bas(i_catch) = v_bas(i_catch)/(settings%model_timestep)
                v_bas(i_catch) = 0.0
            else
                v_bas(i_catch) = v_bas_next
            end if
        end associate
    end subroutine update_catchment_routing

end module catchment_linear_stores
