module output_io

    use, intrinsic :: iso_fortran_env, only: int32, real32
    implicit none
    private
    public :: output_buffers
    public :: allocate_output_buffers
    public :: pack_model_outputs
    public :: open_model_outputs, write_model_outputs, close_model_outputs

    type :: output_buffers
        private
        real(real32), allocatable :: q_river_output(:)
        real(real32), allocatable :: water_surface_elevation_output(:)
        real(real32), allocatable :: total_water_storage_output(:)
        real(real32), allocatable :: flooded_area_output(:)
        real(real32), allocatable :: hand_output(:)
        real(real32), allocatable :: et_output(:)
        real(real32), allocatable :: soil_saturation_output(:)
        real(real32), allocatable :: interception_et_output(:)
        real(real32), allocatable :: soil_vegetation_et_output(:)
        real(real32), allocatable :: open_water_et_output(:)
        real(real32), allocatable :: water_hru_et_output(:)
        real(real32), allocatable :: potential_open_water_et_output(:)
        real(real32), allocatable :: soil_water_output(:)
        real(real32), allocatable :: interception_storage_output(:)
        real(real32), allocatable :: surface_storage_depth_output(:)
        real(real32), allocatable :: subsurface_storage_depth_output(:)
        real(real32), allocatable :: groundwater_storage_depth_output(:)
        real(real32), allocatable :: surface_runoff_depth_output(:)
        real(real32), allocatable :: subsurface_runoff_depth_output(:)
        real(real32), allocatable :: groundwater_runoff_depth_output(:)
        real(real32), allocatable :: surface_water_output(:)
        real(real32), allocatable :: catchment_q_output(:)
    end type output_buffers

contains

    subroutine allocate_output_buffers( &
        & data, &
        & catchment_count)

        type(output_buffers), intent(inout) :: data
        integer(int32), intent(in) :: catchment_count

        allocate (data%q_river_output(catchment_count))
        allocate (data%water_surface_elevation_output(catchment_count))
        allocate (data%flooded_area_output(catchment_count))
        allocate (data%total_water_storage_output(catchment_count))
        allocate (data%hand_output(catchment_count))
        allocate (data%et_output(catchment_count))
        allocate (data%interception_et_output(catchment_count))
        allocate (data%water_hru_et_output(catchment_count))
        allocate (data%soil_vegetation_et_output(catchment_count))
        allocate (data%open_water_et_output(catchment_count))
        allocate (data%potential_open_water_et_output(catchment_count))
        allocate (data%soil_water_output(catchment_count))
        allocate (data%interception_storage_output(catchment_count))
        allocate (data%groundwater_storage_depth_output(catchment_count))
        allocate (data%surface_storage_depth_output(catchment_count))
        allocate (data%subsurface_storage_depth_output(catchment_count))
        allocate (data%groundwater_runoff_depth_output(catchment_count))
        allocate (data%surface_runoff_depth_output(catchment_count))
        allocate (data%subsurface_runoff_depth_output(catchment_count))
        allocate (data%catchment_q_output(catchment_count))
        allocate (data%surface_water_output(catchment_count))
        allocate (data%soil_saturation_output(catchment_count))
    end subroutine allocate_output_buffers

    subroutine open_model_outputs( &
        & io, &
        & basin, &
        & outputs)
        use configuration_types, only: &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry

        implicit none

        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(in) :: basin
        type(output_buffers), intent(in) :: outputs

        call manage_output_files( &
            & io, &
            & basin, &
            & outputs, &
            & 1)
    end subroutine open_model_outputs

    subroutine close_model_outputs( &
        & io, &
        & basin, &
        & outputs)
        use configuration_types, only: &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry

        implicit none

        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(in) :: basin
        type(output_buffers), intent(in) :: outputs

        call manage_output_files( &
            & io, &
            & basin, &
            & outputs, &
            & 0)
    end subroutine close_model_outputs

    subroutine write_model_outputs( &
        & io, &
        & basin, &
        & outputs, &
        & i_step)

        use configuration_types, only: &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry
        use file_units, only: &
            & io_unit_discharge_output, &
            & io_unit_et_output, &
            & io_unit_flooded_area_output, &
            & io_unit_groundwater_flux_output, &
            & io_unit_groundwater_storage_output, &
            & io_unit_hand_output, &
            & io_unit_interception_et_output, &
            & io_unit_interception_storage_output, &
            & io_unit_open_water_et_output, &
            & io_unit_potential_open_water_et_output, &
            & io_unit_runoff_output, &
            & io_unit_soil_saturation_output, &
            & io_unit_soil_vegetation_et_output, &
            & io_unit_soil_water_output, &
            & io_unit_subsurface_flux_output, &
            & io_unit_subsurface_storage_output, &
            & io_unit_surface_flux_output, &
            & io_unit_surface_storage_output, &
            & io_unit_surface_water_output, &
            & io_unit_total_water_storage_output, &
            & io_unit_water_hru_et_output, &
            & io_unit_water_surface_elevation_output

        implicit none

        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(in) :: basin
        type(output_buffers), intent(in) :: outputs

        integer(int32), intent(in) :: i_step
        integer(int32) :: i_catch

        !Writing outputs for selected variables in configuration file
        associate ( &
            & save_q => io%write_discharge, &
            & save_stage => io%write_water_surface_elevation, &
            & save_runoff => io%write_runoff, &
            & save_w_soil => io%write_soil_water, &
            & save_sat => io%write_soil_saturation, &
            & save_w_total => io%write_total_water_storage, &
            & save_hand => io%write_flooded_level, &
            & save_et => io%write_evapotranspiration, &
            & save_et_canopy => io%write_interception_evaporation, &
            & save_et_soil => io%write_soil_vegetation_evapotranspiration, &
            & save_et_water => io%write_open_water_evaporation, &
            & save_et_hru => io%write_water_hru_evaporation, &
            & save_et_pot => io%write_potential_open_water_evaporation, &
            & save_w_river => io%write_surface_water, &
            & save_v_bas => io%write_groundwater_storage, &
            & save_v_int => io%write_subsurface_storage, &
            & save_v_sup => io%write_surface_storage, &
            & save_si => io%write_interception_storage, &
            & save_d_bas => io%write_groundwater_flux, &
            & save_d_int => io%write_subsurface_flux, &
            & save_d_sup => io%write_surface_flux, &
            & save_flood => io%write_flooded_area, &
            & q_rec => outputs%q_river_output, &
            & z_surface_rec => outputs%water_surface_elevation_output, &
            & q_lat_rec => outputs%catchment_q_output, &
            & w_mean_rec => outputs%soil_water_output, &
            & sat_mean_rec => outputs%soil_saturation_output, &
            & w_total_rec => outputs%total_water_storage_output, &
            & hand_rec => outputs%hand_output, &
            & et_rec => outputs%et_output, &
            & et_canopy_rec => outputs%interception_et_output, &
            & et_soil_rec => outputs%soil_vegetation_et_output, &
            & et_water_rec => outputs%open_water_et_output, &
            & et_hru_rec => outputs%water_hru_et_output, &
            & et_pot_rec => outputs%potential_open_water_et_output, &
            & w_river_mean_rec => outputs%surface_water_output, &
            & w_bas_mean_rec => outputs%groundwater_storage_depth_output, &
            & w_int_mean_rec => outputs%subsurface_storage_depth_output, &
            & w_sup_mean_rec => outputs%surface_storage_depth_output, &
            & si_rec => outputs%interception_storage_output, &
            & d_bas_mean_rec => outputs%groundwater_runoff_depth_output, &
            & d_int_mean_rec => outputs%subsurface_runoff_depth_output, &
            & d_sup_mean_rec => outputs%surface_runoff_depth_output, &
            & a_flood_rec => outputs%flooded_area_output, &
            & n_catch => basin%catchment_count)    ! catchment count [1]

            if (save_q == 1) &
                & write (io_unit_discharge_output, rec=i_step) (q_rec(i_catch), i_catch=1, n_catch)

            if (save_stage == 1) &
                & write (io_unit_water_surface_elevation_output, rec=i_step) (z_surface_rec(i_catch), &
                & i_catch=1, n_catch)

            if (save_runoff == 1) &
                & write (io_unit_runoff_output, rec=i_step) (q_lat_rec(i_catch), i_catch=1, n_catch)

            if (save_w_soil == 1) &
                & write (io_unit_soil_water_output, rec=i_step) (w_mean_rec(i_catch), i_catch=1, n_catch)

            if (save_sat == 1) &
                & write (io_unit_soil_saturation_output, rec=i_step) (sat_mean_rec(i_catch), i_catch=1, &
                & n_catch)

            if (save_w_total == 1) &
                & write (io_unit_total_water_storage_output, rec=i_step) (w_total_rec(i_catch), &
                & i_catch=1, n_catch)

            if (save_hand == 1) &
                & write (io_unit_hand_output, rec=i_step) (hand_rec(i_catch), i_catch=1, n_catch)

            if (save_et == 1) &
                & write (io_unit_et_output, rec=i_step) (et_rec(i_catch), i_catch=1, n_catch)

            if (save_et_canopy == 1) &
                & write (io_unit_interception_et_output, rec=i_step) (et_canopy_rec(i_catch), &
                & i_catch=1, n_catch)

            if (save_et_soil == 1) &
                & write (io_unit_soil_vegetation_et_output, rec=i_step) (et_soil_rec(i_catch), &
                & i_catch=1, n_catch)

            if (save_et_water == 1) &
                & write (io_unit_open_water_et_output, rec=i_step) (et_water_rec(i_catch), i_catch=1, &
                & n_catch)

            if (save_et_hru == 1) &
                & write (io_unit_water_hru_et_output, rec=i_step) (et_hru_rec(i_catch), i_catch=1, &
                & n_catch)

            if (save_et_pot == 1) &
                & write (io_unit_potential_open_water_et_output, rec=i_step) (et_pot_rec(i_catch), &
                & i_catch=1, n_catch)

            if (save_w_river == 1) &
                & write (io_unit_surface_water_output, rec=i_step) (w_river_mean_rec(i_catch), i_catch=1, &
                & n_catch)

            if (save_v_bas == 1) &
                & write (io_unit_groundwater_storage_output, rec=i_step) (w_bas_mean_rec(i_catch), &
                & i_catch=1, n_catch)

            if (save_v_int == 1) &
                & write (io_unit_subsurface_storage_output, rec=i_step) (w_int_mean_rec(i_catch), &
                & i_catch=1, n_catch)

            if (save_v_sup == 1) &
                & write (io_unit_surface_storage_output, rec=i_step) (w_sup_mean_rec(i_catch), &
                & i_catch=1, n_catch)

            if (save_si == 1) &
                & write (io_unit_interception_storage_output, rec=i_step) (si_rec(i_catch), &
                & i_catch=1, n_catch)

            if (save_d_bas == 1) &
                & write (io_unit_groundwater_flux_output, rec=i_step) (d_bas_mean_rec(i_catch), &
                & i_catch=1, n_catch)

            if (save_d_int == 1) &
                & write (io_unit_subsurface_flux_output, rec=i_step) (d_int_mean_rec(i_catch), &
                & i_catch=1, n_catch)

            if (save_d_sup == 1) &
                & write (io_unit_surface_flux_output, rec=i_step) (d_sup_mean_rec(i_catch), &
                & i_catch=1, n_catch)

            if (save_flood == 1) &
                & write (io_unit_flooded_area_output, rec=i_step) (a_flood_rec(i_catch), i_catch=1, &
                & n_catch)
        end associate
    end subroutine write_model_outputs

    ! Open or close the configured output streams.
    subroutine manage_output_files( &
        & io, &
        & basin, &
        & outputs, &
        & file_action)

        use configuration_types, only: &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry
        use file_units, only: &
            & io_unit_discharge_output, &
            & io_unit_et_output, &
            & io_unit_flooded_area_output, &
            & io_unit_groundwater_flux_output, &
            & io_unit_groundwater_storage_output, &
            & io_unit_hand_output, &
            & io_unit_interception_et_output, &
            & io_unit_interception_storage_output, &
            & io_unit_open_water_et_output, &
            & io_unit_potential_open_water_et_output, &
            & io_unit_runoff_output, &
            & io_unit_soil_saturation_output, &
            & io_unit_soil_vegetation_et_output, &
            & io_unit_soil_water_output, &
            & io_unit_subsurface_flux_output, &
            & io_unit_subsurface_storage_output, &
            & io_unit_surface_flux_output, &
            & io_unit_surface_storage_output, &
            & io_unit_surface_water_output, &
            & io_unit_total_water_storage_output, &
            & io_unit_water_hru_et_output, &
            & io_unit_water_surface_elevation_output

        implicit none

        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(in) :: basin
        type(output_buffers), intent(in) :: outputs

        integer(int32), intent(in) :: file_action
        integer(int32) :: record_length

        associate ( &
            & q_rec => outputs%q_river_output, &
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & save_q => io%write_discharge, &
            & out_dir => io%output_directory, &
            & save_stage => io%write_water_surface_elevation, &
            & save_runoff => io%write_runoff, &
            & save_w_soil => io%write_soil_water, &
            & save_sat => io%write_soil_saturation, &
            & save_w_total => io%write_total_water_storage, &
            & save_hand => io%write_flooded_level, &
            & save_et => io%write_evapotranspiration, &
            & save_et_canopy => io%write_interception_evaporation, &
            & save_et_soil => io%write_soil_vegetation_evapotranspiration, &
            & save_et_water => io%write_open_water_evaporation, &
            & save_et_hru => io%write_water_hru_evaporation, &
            & save_et_pot => io%write_potential_open_water_evaporation, &
            & save_w_river => io%write_surface_water, &
            & save_v_bas => io%write_groundwater_storage, &
            & save_v_int => io%write_subsurface_storage, &
            & save_v_sup => io%write_surface_storage, &
            & save_si => io%write_interception_storage, &
            & save_d_bas => io%write_groundwater_flux, &
            & save_d_int => io%write_subsurface_flux, &
            & save_d_sup => io%write_surface_flux, &
            & save_flood => io%write_flooded_area)

            if (file_action == 1) then
                inquire (iolength=record_length) q_rec(1:n_catch)
                if (save_q == 1) open (io_unit_discharge_output, file= &
                    & out_dir//'discharge.bin', status='REPLACE', recl=record_length, form= &
                    & 'UNFORMATTED', access='DIRECT')

                if (save_stage == 1) &
                    & open (io_unit_water_surface_elevation_output, file=out_dir//'level.bin', &
                    & status='REPLACE', recl=record_length, form='UNFORMATTED', access='DIRECT')

                if (save_runoff == 1) open (io_unit_runoff_output, file= &
                    & out_dir//'runoff.bin', status='REPLACE', recl=record_length, form= &
                    & 'UNFORMATTED', access='DIRECT')

                if (save_w_soil == 1) open (io_unit_soil_water_output, file= &
                    & out_dir//'soil_water.bin', status='REPLACE', recl=record_length, form= &
                    & 'UNFORMATTED', access='DIRECT')

                if (save_sat == 1) open (io_unit_soil_saturation_output, file= &
                    & out_dir//'soil_saturation.bin', status='REPLACE', recl=record_length, &
                    & form='UNFORMATTED', access='DIRECT')

                if (save_w_total == 1) open (io_unit_total_water_storage_output, &
                    & file=out_dir//'total_water_storage.bin', status='REPLACE', recl= &
                    & record_length, form='UNFORMATTED', access='DIRECT')

                if (save_hand == 1) open (io_unit_hand_output, file= &
                    & out_dir//'flooded_level.bin', status='REPLACE', recl=record_length, &
                    & form='UNFORMATTED', access='DIRECT')

                if (save_et == 1) open (io_unit_et_output, file= &
                    & out_dir//'evapotranspiration.bin', status='REPLACE', recl= &
                    & record_length, form='UNFORMATTED', access='DIRECT')

                if (save_et_canopy == 1) open (io_unit_interception_et_output, file= &
                    & out_dir//'interception_evaporation.bin', status='REPLACE', recl= &
                    & record_length, form='UNFORMATTED', access='DIRECT')

                if (save_et_soil == 1) open (io_unit_soil_vegetation_et_output, file= &
                    & out_dir//'soil_vegetation_evapotranspiration.bin', status='REPLACE', &
                    & recl=record_length, form='UNFORMATTED', access='DIRECT')

                if (save_et_water == 1) open (io_unit_open_water_et_output, file= &
                    & out_dir//'open_water_evaporation.bin', status='REPLACE', recl= &
                    & record_length, form='UNFORMATTED', access='DIRECT')

                if (save_et_hru == 1) open (io_unit_water_hru_et_output, file= &
                    & out_dir//'water_hru_evaporation.bin', status='REPLACE', recl= &
                    & record_length, form='UNFORMATTED', access='DIRECT')

                if (save_et_pot == 1) &
                    & open (io_unit_potential_open_water_et_output, file= &
                    & out_dir//'potential_open_water_evaporation.bin', status='REPLACE', &
                    & recl=record_length, form='UNFORMATTED', access='DIRECT')

                if (save_w_river == 1) open (io_unit_surface_water_output, file= &
                    & out_dir//'surface_water.bin', status='REPLACE', recl=record_length, &
                    & form='UNFORMATTED', access='DIRECT')

                if (save_v_bas == 1) open (io_unit_groundwater_storage_output, &
                    & file=out_dir//'groundwater_storage.bin', status='REPLACE', recl= &
                    & record_length, form='UNFORMATTED', access='DIRECT')

                if (save_v_int == 1) open (io_unit_subsurface_storage_output, file= &
                    & out_dir//'subsurface_storage.bin', status='REPLACE', recl= &
                    & record_length, form='UNFORMATTED', access='DIRECT')

                if (save_v_sup == 1) open (io_unit_surface_storage_output, file= &
                    & out_dir//'surface_storage.bin', status='REPLACE', recl=record_length, &
                    & form='UNFORMATTED', access='DIRECT')

                if (save_si == 1) open (io_unit_interception_storage_output, &
                    & file=out_dir//'interception_storage.bin', status='REPLACE', recl= &
                    & record_length, form='UNFORMATTED', access='DIRECT')

                if (save_d_bas == 1) open (io_unit_groundwater_flux_output, file= &
                    & out_dir//'groundwater_flux.bin', status='REPLACE', recl=record_length, &
                    & form='UNFORMATTED', access='DIRECT')

                if (save_d_int == 1) open (io_unit_subsurface_flux_output, file= &
                    & out_dir//'subsurface_flux.bin', status='REPLACE', recl=record_length, &
                    & form='UNFORMATTED', access='DIRECT')

                if (save_d_sup == 1) open (io_unit_surface_flux_output, file= &
                    & out_dir//'surface_flux.bin', status='REPLACE', recl=record_length, &
                    & form='UNFORMATTED', access='DIRECT')

                if (save_flood == 1) open (io_unit_flooded_area_output, file= &
                    & out_dir//'flooded_area.bin', status='REPLACE', recl=record_length, &
                    & form='UNFORMATTED', access='DIRECT')

            else
                ! output files are being closed
                close (io_unit_discharge_output)
                close (io_unit_water_surface_elevation_output)
                close (io_unit_runoff_output)
                close (io_unit_soil_water_output)
                close (io_unit_soil_saturation_output)
                close (io_unit_total_water_storage_output)
                close (io_unit_hand_output)
                close (io_unit_et_output)
                close (io_unit_interception_et_output)
                close (io_unit_soil_vegetation_et_output)
                close (io_unit_open_water_et_output)
                close (io_unit_water_hru_et_output)
                close (io_unit_potential_open_water_et_output)
                close (io_unit_surface_water_output)
                close (io_unit_groundwater_storage_output)
                close (io_unit_subsurface_storage_output)
                close (io_unit_surface_storage_output)
                close (io_unit_interception_storage_output)
                close (io_unit_groundwater_flux_output)
                close (io_unit_subsurface_flux_output)
                close (io_unit_surface_flux_output)
                close (io_unit_flooded_area_output)

            end if
        end associate
    end subroutine manage_output_files

    subroutine pack_model_outputs( &
        & basin, &
        & channels, &
        & river_coefficients, &
        & exchange, &
        & hydraulics, &
        & diagnostics, &
        & outputs)
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use river_types, only: &
            & river_parameters, &
            & land_river_exchange, &
            & river_state
        use diagnostics_types, only: &
            & water_diagnostics

        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(in) :: river_coefficients
        type(land_river_exchange), intent(in) :: exchange
        type(river_state), intent(in) :: hydraulics
        type(water_diagnostics), intent(in) :: diagnostics
        type(output_buffers), intent(inout) :: outputs
        integer(int32) :: i_catch
        real(real32) :: river_stage

        associate ( &
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & q_rec => outputs%q_river_output, &
            & z_surface_rec => outputs%water_surface_elevation_output, &
            & w_total_rec => outputs%total_water_storage_output, &
            & a_flood_rec => outputs%flooded_area_output, &
            & q_lat_rec => outputs%catchment_q_output, &
            & hand_rec => outputs%hand_output, &
            & et_pot_rec => outputs%potential_open_water_et_output, &
            & et_rec => outputs%et_output, &
            & et_canopy_rec => outputs%interception_et_output, &
            & et_soil_rec => outputs%soil_vegetation_et_output, &
            & et_water_rec => outputs%open_water_et_output, &
            & et_hru_rec => outputs%water_hru_et_output, &
            & w_mean_rec => outputs%soil_water_output, &
            & sat_mean_rec => outputs%soil_saturation_output, &
            & si_rec => outputs%interception_storage_output, &
            & w_sup_mean_rec => outputs%surface_storage_depth_output, &
            & w_int_mean_rec => outputs%subsurface_storage_depth_output, &
            & w_bas_mean_rec => outputs%groundwater_storage_depth_output, &
            & d_sup_mean_rec => outputs%surface_runoff_depth_output, &
            & d_int_mean_rec => outputs%subsurface_runoff_depth_output, &
            & d_bas_mean_rec => outputs%groundwater_runoff_depth_output, &
            & w_river_mean_rec => outputs%surface_water_output, &
            & q_outer_prev => hydraulics%previous_outer_discharge, &    ! previous outer discharge [m3/s]
            & z_surface => hydraulics%water_surface_elevation, &        ! water surface elevation [m]
            & a_flood => hydraulics%current_flooded_area, &             ! current flooded area [km2]
            & w_total => diagnostics%total_water_storage, &                  ! total water storage [mm]
            & et_mean => diagnostics%et%total, &                             ! total ET [mm/step]
            & et_canopy_mean => diagnostics%et%interception, &               ! canopy evaporation [mm/step]
            & et_soil_mean => diagnostics%et%soil_vegetation, &              ! soil and vegetation ET [mm/step]
            & et_water_mean => diagnostics%et%open_water, &                  ! open-water evaporation [mm/step]
            & et_hru_mean => diagnostics%et%water_hru, &                     ! water-HRU evaporation [mm/step]
            & w_mean => diagnostics%land%soil_water, &                       ! soil water [mm]
            & sat_mean => diagnostics%land%soil_saturation, &                ! soil saturation [1]
            & si_mean => diagnostics%land%interception_storage, &            ! interception storage [mm]
            & w_sup_mean => diagnostics%land%surface_storage_depth, &        ! surface storage depth [mm]
            & w_int_mean => diagnostics%land%subsurface_storage_depth, &     ! subsurface storage depth [mm]
            & w_bas_mean => diagnostics%land%groundwater_storage_depth, &    ! groundwater storage depth [mm]
            & d_sup_mean => diagnostics%land%surface_runoff_depth, &         ! surface runoff depth [mm/step]
            & d_int_mean => diagnostics%land%subsurface_runoff_depth, &      ! subsurface runoff depth [mm/step]
            & d_bas_mean => diagnostics%land%groundwater_runoff_depth, &     ! groundwater runoff depth [mm/step]
            & w_river_mean => diagnostics%river%surface_water, &             ! surface water [mm]
            & q_lat => exchange%catchment_q_current, &    ! catchment discharge current [m3/s]
            & et_water_pot => exchange%potential_open_water_et, &
            & z_table => river_coefficients%stage_table, &    ! stage table [m]
            & h_bank => channels%bankfull_depth)    ! bankfull depth [m]

            do i_catch = 1, n_catch
                q_rec(i_catch) = q_outer_prev(i_catch)
                z_surface_rec(i_catch) = real(z_surface(i_catch), real32)
                w_total_rec(i_catch) = real(w_total(i_catch), real32)
                a_flood_rec(i_catch) = real(a_flood(i_catch), real32)
                q_lat_rec(i_catch) = real(q_lat(i_catch), real32)
                river_stage = real(z_surface(i_catch) - real(z_table(1, i_catch), real32), real32)
                hand_rec(i_catch) = river_stage - real(h_bank(i_catch), real32)
                et_pot_rec(i_catch) = real(et_water_pot(i_catch), real32)
            end do

            et_rec = et_mean
            et_canopy_rec = et_canopy_mean
            et_soil_rec = et_soil_mean
            et_water_rec = et_water_mean
            et_hru_rec = et_hru_mean
            w_mean_rec = w_mean
            sat_mean_rec = sat_mean
            si_rec = si_mean
            w_sup_mean_rec = w_sup_mean
            w_int_mean_rec = w_int_mean
            w_bas_mean_rec = w_bas_mean
            d_sup_mean_rec = d_sup_mean
            d_int_mean_rec = d_int_mean
            d_bas_mean_rec = d_bas_mean
            w_river_mean_rec = w_river_mean
        end associate
    end subroutine pack_model_outputs
end module output_io
