module static_input_io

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

        open (io_unit_fixed_parameter, file=io%input_directory//'vegetation.par', status='OLD')

        do i_cli_region = 1, basin%climate_region_count
            ! Read albedo:
            read (io_unit_fixed_parameter, 71) header_text
            read (io_unit_fixed_parameter, 71) header_text
            !#Region
            read (io_unit_fixed_parameter, 71) header_text
            read (io_unit_fixed_parameter, 73) header_text, (month_labels(i_month), i_month=1, 12)
            do i_hru = 1, basin%hru_count
                read (io_unit_fixed_parameter, 72) basin%hru_name(i_hru), (vegetation%albedo(i_hru, i_month, i_cli_region), &
                    & i_month=1, 12)
            end do
            ! Read leaf area index:
            read (io_unit_fixed_parameter, 71) header_text
            read (io_unit_fixed_parameter, 73) header_text, (month_labels(i_month), i_month=1, 12)
            do i_hru = 1, basin%hru_count
                read (io_unit_fixed_parameter, 72) basin%hru_name(i_hru), (vegetation%leaf_area_index(i_hru, i_month, &
                    & i_cli_region), i_month=1, 12)
            end do
            ! Read vegetation height:
            read (io_unit_fixed_parameter, 71) header_text
            read (io_unit_fixed_parameter, 73) header_text, (month_labels(i_month), i_month=1, 12)
            do i_hru = 1, basin%hru_count
                read (io_unit_fixed_parameter, 72) basin%hru_name(i_hru), (vegetation%vegetation_height(i_hru, i_month, &
                    & i_cli_region), i_month=1, 12)
            end do
            ! Read surface resistance:
            read (io_unit_fixed_parameter, 71) header_text
            read (io_unit_fixed_parameter, 73) header_text, (month_labels(i_month), i_month=1, 12)
            do i_hru = 1, basin%hru_count
                read (io_unit_fixed_parameter, 72) basin%hru_name(i_hru), (vegetation%surface_resistance(i_hru, i_month, &
                    & i_cli_region), i_month=1, 12)
            end do
        end do

        vegetation%surface_resistance = vegetation%surface_resistance*1.5
        close (io_unit_fixed_parameter)

        !Open Climate Region file
        open (io_unit_climate_region, file=io%input_directory//'climate.reg', status='OLD')
        read (io_unit_climate_region, 71) header_text
        do i_catch = 1, basin%catchment_count
            read (io_unit_climate_region, 74) ignored_catchment_id, &
                & basin%climate_region(i_catch)
        end do

71      format(a10)
72      format(a10, 12f5.2)
73      format(a10, 12a5)
74      format(2i6)

        return
    end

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
        soil_coefficients%max_soil_water_storage = 0.0
        soil_coefficients%b_arno = 0.0
        soil_coefficients%subsurface_conductivity = 0.0
        soil_coefficients%groundwater_conductivity = 0.0
        soil_coefficients%lambda_brooks_corey = 0.0
        catchment_coefficients%surface_routing_coefficient = 0.0
        catchment_coefficients%groundwater_routing_coefficient = 0.0
        catchment_coefficients%subsurface_routing_coefficient = 0.0

        open (io_unit_calibrated_parameter, file=io%input_directory//'soil.par', status='OLD')
        do i_sub = 1, basin%subbasin_count
            read (io_unit_calibrated_parameter, 72) header_fields(1)
            read (io_unit_calibrated_parameter, 72) (header_fields(header_index), header_index=1, 5)
            do i_hru = 1, basin%hru_count
                read (io_unit_calibrated_parameter, 71) basin%hru_name(i_hru), &
                    & soil_coefficients%max_soil_water_storage(i_sub, i_hru), &
                    & soil_coefficients%b_arno(i_sub, i_hru), &
                    & soil_coefficients%groundwater_conductivity(i_sub, i_hru), &
                    & soil_coefficients%subsurface_conductivity(i_sub, i_hru), &
                    & soil_coefficients%lambda_brooks_corey(i_sub, i_hru), &
                    & soil_coefficients%max_capillary_flux(i_sub, i_hru), &
                    & soil_coefficients%capillary_threshold_fraction(i_sub, i_hru), &
                    & soil_coefficients%floodplain_infiltration_rate(i_sub, i_hru)

            end do

            read (io_unit_calibrated_parameter, 73) header_fields(1), &
                & catchment_coefficients%surface_routing_coefficient(i_sub)
            read (io_unit_calibrated_parameter, 73) header_fields(2), &
                & catchment_coefficients%subsurface_routing_coefficient(i_sub)
            read (io_unit_calibrated_parameter, 73) header_fields(3), &
                & catchment_coefficients%groundwater_routing_coefficient(i_sub)
            read (io_unit_calibrated_parameter, 74) header_fields(4), &
                & catchment_coefficients%specific_baseflow(i_sub)
        end do

        close (io_unit_calibrated_parameter)

71      format(a10, 8f8.3)
72      format(7a10)
73      format(a10, f8.1)
74      format(a10, f8.6)
        return
    end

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

        max_enabled_drainage_area = 0.0

        open (io_unit_catchment_data, file=io%input_directory//'mini.gtp', status='OLD')
        read (io_unit_catchment_data, 77)

        basin%subbasin_outlet_catchment = -999999
        do i_catch = 1, basin%catchment_count
            read (io_unit_catchment_data, *) input_catchment_sequence, catchment_id(i_catch), &
                & basin%catchment_lon(i_catch), basin%catchment_lat(i_catch), &
                & basin%catchment_subbasin(i_catch), basin%catchment_area(i_catch), &
                & basin%drainage_area(i_catch), channels%river_length(i_catch), &
                & channels%river_slope(i_catch), basin%longest_reach_length(i_catch), &
                & basin%longest_reach_slope(i_catch), basin%downstream_catchment(i_catch), &
                & basin%catchment_order(i_catch), river_coefficients%routing_method(i_catch), &
                & channels%river_width(i_catch), channels%bankfull_depth(i_catch), &
                & channels%n_manning(i_catch), (basin%hru_percentage(i_catch, i_hru), &
                & i_hru=1, basin%hru_count)

            river_coefficients%reference_q(i_catch) = 0.333*basin%drainage_area(i_catch)**0.7
            !Calculates reference initial discharge

            ! Check errors in HRU fractions:
            if (sum(basin%hru_percentage(i_catch, :)) > 100.01 .or. &
                & sum(basin%hru_percentage(i_catch, :)) < 99.99 .or. &
                & minval(basin%hru_percentage(i_catch, :)) < 0.0 .or. &
                & maxval(basin%hru_percentage(i_catch, :)) > 100.0) then
                write (*, *) 'Error in the%of HRUs in the catchments', i_catch
                write (*, *) 'Sum=', sum(basin%hru_percentage(i_catch, :)), 'Min=', &
                    & minval(basin%hru_percentage(i_catch, :)), 'no HRU ', &
                    & minloc(basin%hru_percentage(i_catch, :)), 'Max=', maxval(basin%hru_percentage(i_catch, &
                    & :)), ' at HRU', maxloc(basin%hru_percentage(i_catch, :))
                read (*, *)
            end if
            ! Define outlet of sub-basins:
            ! Outlet equals catchment of larger ID code.
            i_sub = basin%catchment_subbasin(i_catch)
            if (basin%subbasin_outlet_catchment(i_sub) < &
                & catchment_id(i_catch)) &
                & basin%subbasin_outlet_catchment(i_sub) &
                & = catchment_id(i_catch)

            ! Route catchments in disabled subbasins with the constant-slope outlet condition.
            if ((basin%catchment_subbasin(i_catch) < settings%first_subbasin) .or. &
                & (basin%catchment_subbasin(i_catch) > settings%last_subbasin)) then
                basin%downstream_catchment(i_catch) = -1
            else
                if (basin%drainage_area(i_catch) > max_enabled_drainage_area) then
                    enabled_outlet_index = i_catch
                    max_enabled_drainage_area = basin%drainage_area(i_catch)
                end if
            end if

        end do

        basin%downstream_catchment(enabled_outlet_index) = -1

        ! Sub-basins = 1
        write (*, *) ''
        write (*, *) 'Minimun reach lenght set to 2.5 km'
        ! Correct length of main river. Minimum length = 2.5 km:
        do i_catch = 1, basin%catchment_count
            channels%river_length(i_catch) = max(channels%river_length(i_catch), 2.5)
        end do
        ! Change units of river slope to m/m
        write (*, *) 'Reach slopes from geometry transformed to m/m'
        channels%river_slope = channels%river_slope/1000.0
        ! Correct length of longest tributary:
        write (*, *) 'Minimum tributarie lenght set to 0.001 km'
        do i_catch = 1, basin%catchment_count
            basin%longest_reach_length(i_catch) = max(basin%longest_reach_length(i_catch), 0.001)
        end do
        write (*, *) 'Radiation calculation is using sunshine'

        ! Redistribute the water HRU before hydrodynamic routing.
        if (routing_settings%routing_mode == 1) then
            write (*, *) 'Redistributing the area of HRU water to other uses'
            !read_calibrated_parameters.F90 must be called before this
            do i_catch = 1, basin%catchment_count
                i_sub = basin%catchment_subbasin(i_catch)
                redistributed_water_hru_percentage = 0.0
                !HRU loop
                do i_hru = 1, basin%hru_count
                    if (soil_coefficients%max_soil_water_storage(i_sub, i_hru) < 0.001) then
                        if (basin%hru_percentage(i_catch, i_hru) > 99.999) then
                            do i_hru_new = 1, basin%hru_count
                                !HRUs will have the same area
                                basin%hru_percentage(i_catch, i_hru) = 100./real(basin%hru_count, real64)
                            end do
                        end if
                        !Eliminating HRU water
                        redistributed_water_hru_percentage = basin%hru_percentage(i_catch, i_hru)
                        basin%hru_percentage(i_catch, i_hru) = 0.0
                    end if
                end do
                ! Redistribute the removed water-HRU fraction among the other HRUs.
                do i_hru = 1, basin%hru_count
                    redistributed_share = basin%hru_percentage(i_catch, i_hru)*redistributed_water_hru_percentage
                    redistributed_share = redistributed_share/(100.-redistributed_water_hru_percentage)
                    basin%hru_percentage(i_catch, i_hru) = basin%hru_percentage(i_catch, i_hru) + redistributed_share
                end do
            end do
        end if

        write (*, *) ''

        close (io_unit_catchment_data)
77      format(i5, 2f15.3, i5, 2f10.1, 2i5, f10.2, f10.6, i5, 6f5.1)
        return
    end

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

        channels%floodplain_point_count = standard_floodplain_point_count
        !Setting the number of floodplain elevations

        ! Opening the flood-stage data.
        inquire (iolength=flood_stage_record_length) channels%floodplain_bottom_elevation
        open (io_unit_flood_stage, file=io%input_directory//'flood_stage.bin', status='old', recl=flood_stage_record_length, &
            & form='UNFORMATTED', access='DIRECT')
        !input binary file with interpolated rainfall data

        !The Structure of interpolate_stage_area.bin file is as follows:
        !2 - Water Level elevations [i_catch = 1,2... catchment_count] as INTEGER(KIND=4)
        ! 3 - Floodplain elevations [i = 1, 2, ... standard_floodplain_point_count] as real64.

        record_index = 1
        read (io_unit_flood_stage, rec=record_index) (channels%floodplain_bottom_elevation(i_catch), i_catch=1, &
            & basin%catchment_count)
        !Fills the vegetation_height values of floodplain increment
        do i_catch = 1, basin%catchment_count
            do data_index = 1, standard_floodplain_point_count
                !For each point floodplain increment, computes the elevation
                elevation_offset = int(floodplain_elevation_increment*data_index)
                channels%floodplain_elevation(data_index, i_catch) = elevation_offset + &
                    & channels%floodplain_bottom_elevation(i_catch)
                !Multiplications between Integer and Real Must be verified
            end do
        end do

        close (io_unit_flood_stage)
        !Close water level binary file

        !Reads the Floodplain Areas
        ! Values are double precision; derive the compiler's direct-access record units.
        inquire (iolength=flood_area_record_length) channels%floodplain_area(:, 1)
        open (io_unit_flood_area, file=io%input_directory//'flood_area.bin', status='old', recl=flood_area_record_length, &
            & form='UNFORMATTED', access='DIRECT')
        !input binary file with Floodplain area

        record_index = 1
        do i_catch = 1, basin%catchment_count
            read (io_unit_flood_area, rec=record_index) (channels%floodplain_area(data_index, i_catch), data_index=1, &
                & standard_floodplain_point_count)
            record_index = record_index + 1
        end do

        close (io_unit_flood_area)
        !Close floodplain area binary file

        ! Read lateral face connections when pseudo-2D routing is enabled.
        if (routing_settings%pseudo_2d_enabled == 1) then
            open (io_unit_face_connection, file=io%input_directory//'floodplain_connections.txt', status='OLD', action='READ')

            ! Records contain the two catchment indices and their separation in metres.
            data_index = 0
            do
                read (io_unit_face_connection, *, iostat=io_status) channels%face_catchment_1(data_index + 1), &
                    & channels%face_catchment_2(data_index + 1), channels%face_distance(data_index + 1)
                if (io_status .ne. 0) exit
                data_index = data_index + 1
            end do
            close (io_unit_face_connection)
            channels%face_count = data_index
        end if

        return
    end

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
        open (io_unit_stage_area, file=io%input_directory//'floodplain_stage_area.txt', status='OLD', action='READ')

        ! Reading data:
        read (io_unit_stage_area, *)
        channels%floodplain_point_count = 0
        do
            read (io_unit_stage_area, *, iostat=io_status) i_catch, channels%floodplain_bottom_elevation(i_catch), &
                & channels%floodplain_elevation(channels%floodplain_point_count(i_catch) + 1, i_catch), &
                & channels%floodplain_area(channels%floodplain_point_count(i_catch) + 1, i_catch)
            if (io_status .ne. 0) exit
            channels%floodplain_point_count(i_catch) = channels%floodplain_point_count(i_catch) + 1
        end do
        close (io_unit_stage_area)

        ! This text face-connection branch remains disabled.
        if (1 == 0) then
            open (io_unit_face_connection, file=io%input_directory//'floodplain_connections.txt', status='OLD', action='READ')

            ! Records contain face ID, two catchments, boundary elevations, and distance.
            connection_index = 0
            do
                read (io_unit_face_connection, *, iostat=io_status) connection_index, channels%face_catchment_1(connection_index), &
                    & channels%first_face_elevation(connection_index), channels%face_catchment_2(connection_index), &
                    & channels%second_face_elevation(connection_index), channels%face_distance(connection_index)
                if (io_status .ne. 0) exit
            end do
            close (io_unit_face_connection)
            channels%face_count = connection_index
        end if

        return
    end

end module static_input_io
