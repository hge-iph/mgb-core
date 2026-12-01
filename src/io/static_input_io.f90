module static_input_io

    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    private
    public :: read_catchment_inputs, read_floodplain_inputs

contains

    subroutine read_catchment_inputs( &
        & settings, &
        & io, &
        & basin, &
        & channels, &
        & soil_coefficients, &
        & vegetation, &
        & catchment_coefficients, &
        & routing_settings, &
        & river_coefficients)

        use configuration_types, only: &
            & run_settings, &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use land_types, only: &
            & soil_parameters, &
            & vegetation_parameters, &
            & catchment_parameters
        use river_types, only: &
            & routing_options, &
            & river_parameters
        use file_units, only: &
            & io_unit_log

        implicit none

        type(run_settings), intent(in) :: settings
        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(inout) :: basin
        type(river_geometry), intent(inout) :: channels
        type(soil_parameters), intent(inout) :: soil_coefficients
        type(vegetation_parameters), intent(inout) :: vegetation
        type(catchment_parameters), intent(inout) :: catchment_coefficients
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(inout) :: river_coefficients

        write (*, *) 'Reading vegetation parameters...'
        write (io_unit_log, *) 'Reading vegetation parameters...'
        call read_fixed_parameters( &
            & io, &
            & basin, &
            & vegetation)
        write (*, *) 'Reading soil parameters...'
        write (io_unit_log, *) 'Reading soil parameters...'
        call read_calibrated_parameters( &
            & io, &
            & basin, &
            & soil_coefficients, &
            & catchment_coefficients)
        write (*, *) 'Reading mini.gtp file...'
        write (io_unit_log, *) 'Reading mini.gtp file...'
        call read_catchment_data( &
            & settings, &
            & io, &
            & basin, &
            & channels, &
            & soil_coefficients, &
            & routing_settings, &
            & river_coefficients)
        write (*, *) 'Reading observed discharge, substitution flows, and climate data...'
        write (io_unit_log, *) 'Reading observed discharge, substitution flows, and climate data...'
    end subroutine read_catchment_inputs

    subroutine read_floodplain_inputs( &
        & io, &
        & basin, &
        & channels, &
        & routing_settings)
        use configuration_types, only: &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & routing_options

        implicit none

        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(inout) :: basin
        type(river_geometry), intent(inout) :: channels
        type(routing_options), intent(in) :: routing_settings

        call read_floodplain_binary_data( &
            & io, &
            & basin, &
            & channels, &
            & routing_settings)
    end subroutine read_floodplain_inputs

    subroutine read_fixed_parameters( &
        & io, &
        & basin, &
        & vegetation)
        ! File with monthly fixed parameters for each HRU.

        use configuration_types, only: &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry
        use land_types, only: &
            & vegetation_parameters
        use file_units, only: &
            & io_unit_climate_region, &
            & io_unit_fixed_parameter

        implicit none

        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(inout) :: basin
        type(vegetation_parameters), intent(inout) :: vegetation

        integer(int32) :: i_month
        integer(int32) :: i_cli_region
        integer(int32) :: i_catch
        integer(int32) :: i_hru
        integer(int32) :: ignored_catchment_id
        character(20) :: header_text
        character(5) :: month_labels(12)

        associate ( &
            & in_dir => io%input_directory, &
            & n_climate => basin%climate_region_count, &    ! climate region count [1]
            & n_hru => basin%hru_count, &                   ! hru count [1]
            & hru_name => basin%hru_name, &
            & n_catch => basin%catchment_count, &           ! catchment count [1]
            & climate_id => basin%climate_region, &
            & alb => vegetation%albedo, &                 ! albedo [1]
            & lai => vegetation%leaf_area_index, &        ! leaf area index [1]
            & z_veg => vegetation%vegetation_height, &    ! vegetation height [m]
            & rs => vegetation%surface_resistance)        ! surface resistance [s/m]

            open (io_unit_fixed_parameter, file=in_dir//'vegetation.par', status='OLD')

            do i_cli_region = 1, n_climate
                ! Read albedo:
                read (io_unit_fixed_parameter, 71) header_text
                read (io_unit_fixed_parameter, 71) header_text
                !#Region
                read (io_unit_fixed_parameter, 71) header_text
                read (io_unit_fixed_parameter, 73) header_text, (month_labels(i_month), i_month=1, 12)
                do i_hru = 1, n_hru
                    read (io_unit_fixed_parameter, 72) hru_name(i_hru), (alb(i_hru, i_month, i_cli_region), &
                        & i_month=1, 12)
                end do
                ! Read leaf area index:
                read (io_unit_fixed_parameter, 71) header_text
                read (io_unit_fixed_parameter, 73) header_text, (month_labels(i_month), i_month=1, 12)
                do i_hru = 1, n_hru
                    read (io_unit_fixed_parameter, 72) hru_name(i_hru), (lai(i_hru, i_month, &
                        & i_cli_region), i_month=1, 12)
                end do
                ! Read vegetation height:
                read (io_unit_fixed_parameter, 71) header_text
                read (io_unit_fixed_parameter, 73) header_text, (month_labels(i_month), i_month=1, 12)
                do i_hru = 1, n_hru
                    read (io_unit_fixed_parameter, 72) hru_name(i_hru), (z_veg(i_hru, i_month, &
                        & i_cli_region), i_month=1, 12)
                end do
                ! Read surface resistance:
                read (io_unit_fixed_parameter, 71) header_text
                read (io_unit_fixed_parameter, 73) header_text, (month_labels(i_month), i_month=1, 12)
                do i_hru = 1, n_hru
                    read (io_unit_fixed_parameter, 72) hru_name(i_hru), (rs(i_hru, i_month, &
                        & i_cli_region), i_month=1, 12)
                end do
            end do

            close (io_unit_fixed_parameter)

            !Open Climate Region file
            open (io_unit_climate_region, file=in_dir//'climate.reg', status='OLD')
            read (io_unit_climate_region, 71) header_text
            do i_catch = 1, n_catch
                read (io_unit_climate_region, 74) ignored_catchment_id, &
                    & climate_id(i_catch)
            end do

71 format(a10)
72 format(a10, 12f5.2)
73 format(a10, 12a5)
74 format(2i6)
        end associate
    end subroutine read_fixed_parameters

    subroutine read_calibrated_parameters( &
        & io, &
        & basin, &
        & soil_coefficients, &
        & catchment_coefficients)
        ! Reads soil and routing calibration parameters.

        use configuration_types, only: &
            & io_settings, &
            & max_subbasin_count
        use geometry_types, only: &
            & catchment_geometry
        use land_types, only: &
            & soil_parameters, &
            & catchment_parameters
        use file_units, only: &
            & io_unit_calibrated_parameter

        implicit none

        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(inout) :: basin
        type(soil_parameters), intent(inout) :: soil_coefficients
        type(catchment_parameters), intent(inout) :: catchment_coefficients

        character(10) :: header_fields(max_subbasin_count)
        integer(int32) :: i_sub
        integer(int32) :: header_index
        integer(int32) :: i_hru

        ! Specific base flow (M3/S/KM2): specific_baseflow(subbasin_count)
        associate ( &
            & wm_soil => soil_coefficients%max_soil_water_storage, &           ! max soil water storage [mm]
            & b_soil => soil_coefficients%b_arno, &
            & k_int => soil_coefficients%subsurface_conductivity, &            ! subsurface conductivity [mm/day]
            & k_bas => soil_coefficients%groundwater_conductivity, &           ! groundwater conductivity [mm/day]
            & lambda_soil => soil_coefficients%lambda_brooks_corey, &
            & cap_max => soil_coefficients%max_capillary_flux, &               ! max capillary flux [mm/day]
            & cap_frac => soil_coefficients%capillary_threshold_fraction, &    ! capillary threshold fraction [1]
            & k_flood => soil_coefficients%floodplain_infiltration_rate, &     ! floodplain infiltration rate [mm/day]
            & k_sup_route => catchment_coefficients%surface_routing_coefficient, &        ! surface routing coefficient [1]
            & k_bas_route => catchment_coefficients%groundwater_routing_coefficient, &    ! groundwater routing coefficient [h]
            & k_int_route => catchment_coefficients%subsurface_routing_coefficient, &     ! subsurface routing coefficient [1]
            & q_bas_spec => catchment_coefficients%specific_baseflow, &                   ! specific baseflow [m3/s/km2]
            & in_dir => io%input_directory, &
            & n_sub => basin%subbasin_count, &    ! subbasin count [1]
            & n_hru => basin%hru_count, &         ! hru count [1]
            & hru_name => basin%hru_name)

            wm_soil = 0.0
            b_soil = 0.0
            k_int = 0.0
            k_bas = 0.0
            lambda_soil = 0.0
            k_sup_route = 0.0
            k_bas_route = 0.0
            k_int_route = 0.0

            open (io_unit_calibrated_parameter, file=in_dir//'soil.par', status='OLD')
            do i_sub = 1, n_sub
                read (io_unit_calibrated_parameter, 72) header_fields(1)
                read (io_unit_calibrated_parameter, 72) (header_fields(header_index), header_index=1, 5)
                do i_hru = 1, n_hru
                    read (io_unit_calibrated_parameter, 71) hru_name(i_hru), &
                        & wm_soil(i_sub, i_hru), &
                        & b_soil(i_sub, i_hru), &
                        & k_bas(i_sub, i_hru), &
                        & k_int(i_sub, i_hru), &
                        & lambda_soil(i_sub, i_hru), &
                        & cap_max(i_sub, i_hru), &
                        & cap_frac(i_sub, i_hru), &
                        & k_flood(i_sub, i_hru)
                    if (.not. ieee_is_finite(k_flood(i_sub, i_hru)) .or. k_flood(i_sub, i_hru) < 0.0) &
                        & error stop 'soil.par Kinf must be finite and nonnegative [mm/day]'

                end do

                read (io_unit_calibrated_parameter, 73) header_fields(1), &
                    & k_sup_route(i_sub)
                read (io_unit_calibrated_parameter, 73) header_fields(2), &
                    & k_int_route(i_sub)
                read (io_unit_calibrated_parameter, 73) header_fields(3), &
                    & k_bas_route(i_sub)
                read (io_unit_calibrated_parameter, 74) header_fields(4), &
                    & q_bas_spec(i_sub)
            end do

            close (io_unit_calibrated_parameter)

71 format(a10, 8f8.3)
72 format(7a10)
73 format(a10, f8.1)
74 format(a10, f8.6)
        end associate
    end subroutine read_calibrated_parameters

    subroutine read_catchment_data( &
        & settings, &
        & io, &
        & basin, &
        & channels, &
        & soil_coefficients, &
        & routing_settings, &
        & river_coefficients)

        use configuration_types, only: &
            & run_settings, &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use land_types, only: &
            & soil_parameters
        use river_types, only: &
            & routing_options, &
            & river_parameters
        use file_units, only: &
            & io_unit_catchment_data

        implicit none

        type(run_settings), intent(in) :: settings
        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(inout) :: basin
        type(river_geometry), intent(inout) :: channels
        type(soil_parameters), intent(in) :: soil_coefficients
        type(routing_options), intent(in) :: routing_settings
        type(river_parameters), intent(inout) :: river_coefficients

        integer(int32) :: catchment_id(basin%catchment_count)
        integer(int32) :: i_hru_new
        integer(int32) :: enabled_outlet_index
        integer(int32) :: input_catchment_sequence
        integer(int32) :: i_catch
        integer(int32) :: i_hru
        integer(int32) :: i_sub
        real(real32) :: max_enabled_drainage_area
        real(real32) :: redistributed_water_hru_percentage
        real(real32) :: redistributed_share

        associate ( &
            & in_dir => io%input_directory, &
            & sub_outlet => basin%subbasin_outlet_catchment, &
            & n_catch => basin%catchment_count, &        ! catchment count [1]
            & lon => basin%catchment_lon, &              ! catchment lon [deg]
            & lat => basin%catchment_lat, &              ! catchment lat [deg]
            & sub_of_catch => basin%catchment_subbasin, &
            & a_catch => basin%catchment_area, &         ! catchment area [km2]
            & a_drain => basin%drainage_area, &          ! drainage area [km2]
            & l_main => basin%longest_reach_length, &    ! longest reach length [km]
            & s_main => basin%longest_reach_slope, &     ! longest reach slope [m/km]
            & downstream => basin%downstream_catchment, &
            & order => basin%catchment_order, &          ! catchment order [1]
            & hru_pct => basin%hru_percentage, &         ! hru percentage [%]
            & n_hru => basin%hru_count, &                ! hru count [1]
            & l_chan => channels%river_length, &      ! river length [km]
            & s_chan => channels%river_slope, &
            & b_chan => channels%river_width, &       ! river width [m]
            & h_bank => channels%bankfull_depth, &    ! bankfull depth [m]
            & n_chan => channels%n_manning, &         ! Manning roughness [s/m^(1/3)]
            & river_method => river_coefficients%routing_method, &
            & q_ref => river_coefficients%reference_q, &    ! reference discharge [m3/s]
            & sub_first => settings%first_subbasin, &
            & sub_last => settings%last_subbasin, &
            & route_mode => routing_settings%routing_mode, &
            & wm_soil => soil_coefficients%max_soil_water_storage)    ! max soil water storage [mm]

            max_enabled_drainage_area = 0.0

            open (io_unit_catchment_data, file=in_dir//'mini.gtp', status='OLD')
            read (io_unit_catchment_data, 77)

            sub_outlet = -999999
            do i_catch = 1, n_catch
                read (io_unit_catchment_data, *) input_catchment_sequence, catchment_id(i_catch), &
                    & lon(i_catch), lat(i_catch), &
                    & sub_of_catch(i_catch), a_catch(i_catch), &
                    & a_drain(i_catch), l_chan(i_catch), &
                    & s_chan(i_catch), l_main(i_catch), &
                    & s_main(i_catch), downstream(i_catch), &
                    & order(i_catch), river_method(i_catch), &
                    & b_chan(i_catch), h_bank(i_catch), &
                    & n_chan(i_catch), (hru_pct(i_catch, i_hru), &
                    & i_hru=1, n_hru)

                q_ref(i_catch) = routing_settings%reference_discharge_coefficient* &
                    & a_drain(i_catch)**routing_settings%reference_discharge_exponent
                !Calculates reference initial discharge

                ! Check errors in HRU fractions:
                if (sum(hru_pct(i_catch, :)) > 100.01 .or. &
                    & sum(hru_pct(i_catch, :)) < 99.99 .or. &
                    & minval(hru_pct(i_catch, :)) < 0.0 .or. &
                    & maxval(hru_pct(i_catch, :)) > 100.0) then
                    write (*, *) 'Error in the%of HRUs in the catchments', i_catch
                    write (*, *) 'Sum=', sum(hru_pct(i_catch, :)), 'Min=', &
                        & minval(hru_pct(i_catch, :)), 'no HRU ', &
                        & minloc(hru_pct(i_catch, :)), 'Max=', maxval(hru_pct(i_catch, &
                        & :)), ' at HRU', maxloc(hru_pct(i_catch, :))
                    read (*, *)
                end if
                ! Define outlet of sub-basins:
                ! Outlet equals catchment of larger ID code.
                i_sub = sub_of_catch(i_catch)
                if (sub_outlet(i_sub) < &
                    & catchment_id(i_catch)) &
                    & sub_outlet(i_sub) &
                    & = catchment_id(i_catch)

                ! Route catchments in disabled subbasins with the constant-slope outlet condition.
                if ((sub_of_catch(i_catch) < sub_first) .or. &
                    & (sub_of_catch(i_catch) > sub_last)) then
                    downstream(i_catch) = -1
                else
                    if (a_drain(i_catch) > max_enabled_drainage_area) then
                        enabled_outlet_index = i_catch
                        max_enabled_drainage_area = a_drain(i_catch)
                    end if
                end if

            end do

            downstream(enabled_outlet_index) = -1

            ! Sub-basins = 1
            write (*, *) ''
            write (*, *) 'Minimun reach lenght set to 2.5 km'
            ! Correct length of main river. Minimum length = 2.5 km:
            do i_catch = 1, n_catch
                l_chan(i_catch) = max(l_chan(i_catch), 2.5)
            end do
            ! Change units of river slope to m/m
            write (*, *) 'Reach slopes from geometry transformed to m/m'
            s_chan = s_chan/1000.0
            ! Correct length of longest tributary:
            write (*, *) 'Minimum tributarie lenght set to 0.001 km'
            do i_catch = 1, n_catch
                l_main(i_catch) = max(l_main(i_catch), 0.001)
            end do
            write (*, *) 'Radiation calculation is using sunshine'

            ! Redistribute the water HRU before hydrodynamic routing.
            if (route_mode == 1) then
                write (*, *) 'Redistributing the area of HRU water to other uses'
                !read_calibrated_parameters.F90 must be called before this
                do i_catch = 1, n_catch
                    i_sub = sub_of_catch(i_catch)
                    redistributed_water_hru_percentage = 0.0
                    !HRU loop
                    do i_hru = 1, n_hru
                        if (wm_soil(i_sub, i_hru) < 0.001) then
                            if (hru_pct(i_catch, i_hru) > 99.999) then
                                do i_hru_new = 1, n_hru
                                    !HRUs will have the same area
                                    hru_pct(i_catch, i_hru) = 100./real(n_hru, real64)
                                end do
                            end if
                            !Eliminating HRU water
                            redistributed_water_hru_percentage = hru_pct(i_catch, i_hru)
                            hru_pct(i_catch, i_hru) = 0.0
                        end if
                    end do
                    ! Redistribute the removed water-HRU fraction among the other HRUs.
                    do i_hru = 1, n_hru
                        redistributed_share = hru_pct(i_catch, i_hru)*redistributed_water_hru_percentage
                        redistributed_share = redistributed_share/(100.-redistributed_water_hru_percentage)
                        hru_pct(i_catch, i_hru) = hru_pct(i_catch, i_hru) + redistributed_share
                    end do
                end do
            end if

            write (*, *) ''

            do i_catch = 1, n_catch
                i_sub = sub_of_catch(i_catch)
                if (i_sub < sub_first .or. i_sub > sub_last) cycle
                do i_hru = 1, n_hru
                    if (hru_pct(i_catch, i_hru) < 0.0001 .or. wm_soil(i_sub, i_hru) <= 0.001) cycle
                    if (.not. ieee_is_finite(soil_coefficients%capillary_threshold_fraction(i_sub, i_hru)) .or. &
                        & soil_coefficients%capillary_threshold_fraction(i_sub, i_hru) <= 0.0 .or. &
                        & soil_coefficients%capillary_threshold_fraction(i_sub, i_hru) >= 1.0) then
                        write (*, *) 'Invalid WC at catchment, subbasin, HRU:', i_catch, i_sub, i_hru
                        error stop 'soil.par WC must be finite and in (0,1) for active soil HRUs'
                    end if
                end do
            end do

            close (io_unit_catchment_data)
77 format(i5, 2f15.3, i5, 2f10.1, 2i5, f10.2, f10.6, i5, 6f5.1)
        end associate
    end subroutine read_catchment_data

    subroutine read_floodplain_binary_data( &
        & io, &
        & basin, &
        & channels, &
        & routing_settings)

        use configuration_types, only: &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & routing_options
        use file_units, only: &
            & io_unit_face_connection, &
            & io_unit_flood_area, &
            & io_unit_flood_stage

        implicit none

        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(inout) :: basin
        type(river_geometry), intent(inout) :: channels
        type(routing_options), intent(in) :: routing_settings

        integer(int32) :: data_index
        integer(int32) :: record_index
        integer(int32) :: i_catch
        integer(int32) :: io_status
        integer(int32) :: flood_area_record_length
        integer(int32) :: flood_stage_record_length
        integer(int32) :: elevation_offset
        integer(int32), parameter :: floodplain_elevation_increment = 1
        !Increment in floodplain is assumed to be 1m
        integer(int32), parameter :: standard_floodplain_point_count = 100
        !Standard number of elevation points in floodplain

        associate ( &
            & n_flood => channels%floodplain_point_count, &       ! floodplain point count [1]
            & z_bed => channels%floodplain_bottom_elevation, &    ! floodplain bottom elevation [m]
            & z_flood => channels%floodplain_elevation, &         ! floodplain elevation [m]
            & a_flood_table => channels%floodplain_area, &        ! floodplain area [km2]
            & face_up => channels%face_catchment_1, &
            & face_down => channels%face_catchment_2, &
            & dx_face => channels%face_distance, &                ! face distance [m]
            & n_face => channels%face_count, &                    ! face count [1]
            & in_dir => io%input_directory, &
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & use_2d => routing_settings%pseudo_2d_enabled)

            n_flood = standard_floodplain_point_count
            !Setting the number of floodplain elevations

            ! Opening the flood-stage data.
            inquire (iolength=flood_stage_record_length) z_bed
            open (io_unit_flood_stage, file=in_dir//'flood_stage.bin', status='old', recl=flood_stage_record_length, &
                & form='UNFORMATTED', access='DIRECT')
            !input binary file with interpolated rainfall data

            !The Structure of interpolate_stage_area.bin file is as follows:
            !2 - Water Level elevations [i_catch = 1,2... catchment_count] as INTEGER(KIND=4)
            ! 3 - Floodplain elevations [i = 1, 2, ... standard_floodplain_point_count] as real64.

            record_index = 1
            read (io_unit_flood_stage, rec=record_index) (z_bed(i_catch), i_catch=1, &
                & n_catch)
            !Fills the vegetation_height values of floodplain increment
            do i_catch = 1, n_catch
                do data_index = 1, standard_floodplain_point_count
                    !For each point floodplain increment, computes the elevation
                    elevation_offset = int(floodplain_elevation_increment*data_index)
                    z_flood(data_index, i_catch) = elevation_offset + z_bed(i_catch)
                    !Multiplications between Integer and Real Must be verified
                end do
            end do

            close (io_unit_flood_stage)
            !Close water level binary file

            !Reads the Floodplain Areas
            ! Values are double precision; derive the compiler's direct-access record units.
            inquire (iolength=flood_area_record_length) a_flood_table(:, 1)
            open (io_unit_flood_area, file=in_dir//'flood_area.bin', status='old', recl=flood_area_record_length, &
                & form='UNFORMATTED', access='DIRECT')
            !input binary file with Floodplain area

            record_index = 1
            do i_catch = 1, n_catch
                read (io_unit_flood_area, rec=record_index) (a_flood_table(data_index, i_catch), data_index=1, &
                    & standard_floodplain_point_count)
                record_index = record_index + 1
            end do

            close (io_unit_flood_area)
            !Close floodplain area binary file

            ! Read lateral face connections when pseudo-2D routing is enabled.
            if (use_2d == 1) then
                open (io_unit_face_connection, file=in_dir//'floodplain_connections.txt', status='OLD', action='READ')

                ! Records contain the two catchment indices and their separation in metres.
                data_index = 0
                do
                    read (io_unit_face_connection, *, iostat=io_status) face_up(data_index + 1), &
                        & face_down(data_index + 1), dx_face(data_index + 1)
                    if (io_status .ne. 0) exit
                    data_index = data_index + 1
                end do
                close (io_unit_face_connection)
                n_face = data_index
            end if
        end associate
    end subroutine read_floodplain_binary_data

    subroutine read_floodplain_text_data( &
        & io, &
        & channels)

        use configuration_types, only: &
            & io_settings
        use geometry_types, only: &
            & river_geometry
        use file_units, only: &
            & io_unit_face_connection, &
            & io_unit_stage_area

        implicit none

        type(io_settings), intent(in) :: io
        type(river_geometry), intent(inout) :: channels

        integer(int32) :: connection_index
        integer(int32) :: i_catch
        integer(int32) :: io_status

        ! Opening the floodplain stage-area data.
        associate ( &
            & in_dir => io%input_directory, &
            & n_flood => channels%floodplain_point_count, &       ! floodplain point count [1]
            & z_bed => channels%floodplain_bottom_elevation, &    ! floodplain bottom elevation [m]
            & z_flood => channels%floodplain_elevation, &         ! floodplain elevation [m]
            & a_flood_table => channels%floodplain_area, &        ! floodplain area [km2]
            & face_up => channels%face_catchment_1, &
            & z_face_up => channels%first_face_elevation, &       ! first face elevation [m]
            & face_down => channels%face_catchment_2, &
            & z_face_down => channels%second_face_elevation, &    ! second face elevation [m]
            & dx_face => channels%face_distance, &                ! face distance [m]
            & n_face => channels%face_count)                      ! face count [1]

            open (io_unit_stage_area, file=in_dir//'floodplain_stage_area.txt', status='OLD', action='READ')

            ! Reading data:
            read (io_unit_stage_area, *)
            n_flood = 0
            do
                read (io_unit_stage_area, *, iostat=io_status) i_catch, z_bed(i_catch), &
                    & z_flood(n_flood(i_catch) + 1, i_catch), &
                    & a_flood_table(n_flood(i_catch) + 1, i_catch)
                if (io_status .ne. 0) exit
                n_flood(i_catch) = n_flood(i_catch) + 1
            end do
            close (io_unit_stage_area)

            ! This text face-connection branch remains disabled.
            if (1 == 0) then
                open (io_unit_face_connection, file=in_dir//'floodplain_connections.txt', status='OLD', action='READ')

                ! Records contain face ID, two catchments, boundary elevations, and distance.
                connection_index = 0
                do
                    read (io_unit_face_connection, *, iostat=io_status) connection_index, face_up(connection_index), &
                        & z_face_up(connection_index), face_down(connection_index), &
                        & z_face_down(connection_index), dx_face(connection_index)
                    if (io_status .ne. 0) exit
                end do
                close (io_unit_face_connection)
                n_face = connection_index
            end if
        end associate
    end subroutine read_floodplain_text_data

end module static_input_io
