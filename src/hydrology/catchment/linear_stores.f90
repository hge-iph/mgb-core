module catchment_linear_stores

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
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

        ! Symbols:
        ! i_catch catchment index [1]
        ! l_reach longest reach length [km]
        ! dh      reach elevation difference [m]
        integer(int32) :: i_catch
        real(real64) :: l_reach
        real(real64) :: dh

        ! Calculates Time of Concentration (i.e. time of travel) for Catchment
        do i_catch = 1, basin%catchment_count
            l_reach = basin%longest_reach_length(i_catch)
            dh = basin%longest_reach_slope(i_catch)*basin%longest_reach_length(i_catch)
            catchment_coefficients%time_of_concentration(i_catch) = 3600.*((0.868*l_reach**3.0)/dh)**0.385
        end do

        return
    end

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
        real(real64) :: tk_bas
        real(real64) :: tk_int
        real(real64) :: tk_sup
        real(real64) :: v_bas_next
        real(real64) :: v_int_next
        real(real64) :: v_sup_next
        ! Calculates catchment discharges
        tk_bas = catchment_coefficients%groundwater_routing_coefficient(i_sub)*3600.
        ! groundwater_routing_coefficient is defined in hours in parameter file ! convert to
        ! seconds
        tk_int = catchment_coefficients%subsurface_routing_coefficient(i_sub)* catchment_coefficients%time_of_concentration(i_catch)
        ! subsurface_routing_coefficient is defined in parameter file
        tk_sup = catchment_coefficients%surface_routing_coefficient(i_sub)*catchment_coefficients%time_of_concentration(i_catch)
        ! surface_routing_coefficient is defined in parameter file
        exchange%groundwater_q(i_catch) = stores%groundwater_storage(i_catch)/tk_bas
        exchange%subsurface_q(i_catch) = stores%subsurface_storage(i_catch)/tk_int
        exchange%surface_q(i_catch) = stores%surface_storage(i_catch)/tk_sup

        ! Updates Volumes (m3)
        v_bas_next = stores%groundwater_storage(i_catch) - exchange%groundwater_q(i_catch)*settings%model_timestep
        v_int_next = stores%subsurface_storage(i_catch) - exchange%subsurface_q(i_catch)*settings%model_timestep
        v_sup_next = stores%surface_storage(i_catch) - exchange%surface_q(i_catch)*settings%model_timestep

        ! Assume that surface reservoir can have negative volumes to address floodplain
        ! evaporation
        if (routing_method == 0) then
            if (v_sup_next .lt. 0.0) then
                !surface
                exchange%surface_q(i_catch) = stores%surface_storage(i_catch)/(settings%model_timestep)
                stores%surface_storage(i_catch) = 0.0
            else
                stores%surface_storage(i_catch) = v_sup_next
            end if
        else

            if (stores%surface_storage(i_catch) < 0.0) then
                ! Negative discharge is instantly taken in next time interval, without phase shift
                exchange%surface_q(i_catch) = stores%surface_storage(i_catch)/(settings%model_timestep)
                stores%surface_storage(i_catch) = 0.0
            elseif (v_sup_next < 0.0) then
                exchange%surface_q(i_catch) = stores%surface_storage(i_catch)/(settings%model_timestep)
                stores%surface_storage(i_catch) = 0.0
            else
                stores%surface_storage(i_catch) = v_sup_next
            end if

        end if

        if (v_int_next .lt. 0.0) then
            !sub-surface
            exchange%subsurface_q(i_catch) = stores%subsurface_storage(i_catch)/(settings%model_timestep)
            stores%subsurface_storage(i_catch) = 0.0
        else
            stores%subsurface_storage(i_catch) = v_int_next
        end if
        if (v_bas_next .lt. 0.0) then
            !groundwater
            exchange%groundwater_q(i_catch) = stores%groundwater_storage(i_catch)/(settings%model_timestep)
            stores%groundwater_storage(i_catch) = 0.0
        else
            stores%groundwater_storage(i_catch) = v_bas_next
        end if
        !Ends drying linear reservoirs verification

    end subroutine update_catchment_routing

end module catchment_linear_stores
