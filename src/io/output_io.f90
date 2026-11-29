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
        if (io%write_discharge == 1) &
            & write (io_unit_discharge_output, rec=i_step) (outputs%q_river_output(i_catch), i_catch=1, basin%catchment_count)

        if (io%write_water_surface_elevation == 1) &
            & write (io_unit_water_surface_elevation_output, rec=i_step) (outputs%water_surface_elevation_output(i_catch), &
            & i_catch=1, basin%catchment_count)

        if (io%write_runoff == 1) &
            & write (io_unit_runoff_output, rec=i_step) (outputs%catchment_q_output(i_catch), i_catch=1, basin%catchment_count)

        if (io%write_soil_water == 1) &
            & write (io_unit_soil_water_output, rec=i_step) (outputs%soil_water_output(i_catch), i_catch=1, basin%catchment_count)

        if (io%write_soil_saturation == 1) &
            & write (io_unit_soil_saturation_output, rec=i_step) (outputs%soil_saturation_output(i_catch), i_catch=1, &
            & basin%catchment_count)

        if (io%write_total_water_storage == 1) &
            & write (io_unit_total_water_storage_output, rec=i_step) (outputs%total_water_storage_output(i_catch), &
            & i_catch=1, basin%catchment_count)

        if (io%write_flooded_level == 1) &
            & write (io_unit_hand_output, rec=i_step) (outputs%hand_output(i_catch), i_catch=1, basin%catchment_count)

        if (io%write_evapotranspiration == 1) &
            & write (io_unit_et_output, rec=i_step) (outputs%et_output(i_catch), i_catch=1, basin%catchment_count)

        if (io%write_interception_evaporation == 1) &
            & write (io_unit_interception_et_output, rec=i_step) (outputs%interception_et_output(i_catch), &
            & i_catch=1, basin%catchment_count)

        if (io%write_soil_vegetation_evapotranspiration == 1) &
            & write (io_unit_soil_vegetation_et_output, rec=i_step) (outputs%soil_vegetation_et_output(i_catch), &
            & i_catch=1, basin%catchment_count)

        if (io%write_open_water_evaporation == 1) &
            & write (io_unit_open_water_et_output, rec=i_step) (outputs%open_water_et_output(i_catch), i_catch=1, &
            & basin%catchment_count)

        if (io%write_water_hru_evaporation == 1) &
            & write (io_unit_water_hru_et_output, rec=i_step) (outputs%water_hru_et_output(i_catch), i_catch=1, &
            & basin%catchment_count)

        if (io%write_potential_open_water_evaporation == 1) &
            & write (io_unit_potential_open_water_et_output, rec=i_step) (outputs%potential_open_water_et_output(i_catch), &
            & i_catch=1, basin%catchment_count)

        if (io%write_surface_water == 1) &
            & write (io_unit_surface_water_output, rec=i_step) (outputs%surface_water_output(i_catch), i_catch=1, &
            & basin%catchment_count)

        if (io%write_groundwater_storage == 1) &
            & write (io_unit_groundwater_storage_output, rec=i_step) (outputs%groundwater_storage_depth_output(i_catch), &
            & i_catch=1, basin%catchment_count)

        if (io%write_subsurface_storage == 1) &
            & write (io_unit_subsurface_storage_output, rec=i_step) (outputs%subsurface_storage_depth_output(i_catch), &
            & i_catch=1, basin%catchment_count)

        if (io%write_surface_storage == 1) &
            & write (io_unit_surface_storage_output, rec=i_step) (outputs%surface_storage_depth_output(i_catch), &
            & i_catch=1, basin%catchment_count)

        if (io%write_interception_storage == 1) &
            & write (io_unit_interception_storage_output, rec=i_step) (outputs%interception_storage_output(i_catch), &
            & i_catch=1, basin%catchment_count)

        if (io%write_groundwater_flux == 1) &
            & write (io_unit_groundwater_flux_output, rec=i_step) (outputs%groundwater_runoff_depth_output(i_catch), &
            & i_catch=1, basin%catchment_count)

        if (io%write_subsurface_flux == 1) &
            & write (io_unit_subsurface_flux_output, rec=i_step) (outputs%subsurface_runoff_depth_output(i_catch), &
            & i_catch=1, basin%catchment_count)

        if (io%write_surface_flux == 1) &
            & write (io_unit_surface_flux_output, rec=i_step) (outputs%surface_runoff_depth_output(i_catch), &
            & i_catch=1, basin%catchment_count)

        if (io%write_flooded_area == 1) &
            & write (io_unit_flooded_area_output, rec=i_step) (outputs%flooded_area_output(i_catch), i_catch=1, &
            & basin%catchment_count)

    end subroutine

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

        if (file_action == 1) then
            inquire (iolength=record_length) outputs%q_river_output(1:basin%catchment_count)
            if (io%write_discharge == 1) open (io_unit_discharge_output, file= &
                & io%output_directory//'discharge.bin', status='REPLACE', recl=record_length, form= &
                & 'UNFORMATTED', access='DIRECT')

            if (io%write_water_surface_elevation == 1) &
                & open (io_unit_water_surface_elevation_output, file=io%output_directory//'level.bin', &
                & status='REPLACE', recl=record_length, form='UNFORMATTED', access='DIRECT')

            if (io%write_runoff == 1) open (io_unit_runoff_output, file= &
                & io%output_directory//'runoff.bin', status='REPLACE', recl=record_length, form= &
                & 'UNFORMATTED', access='DIRECT')

            if (io%write_soil_water == 1) open (io_unit_soil_water_output, file= &
                & io%output_directory//'soil_water.bin', status='REPLACE', recl=record_length, form= &
                & 'UNFORMATTED', access='DIRECT')

            if (io%write_soil_saturation == 1) open (io_unit_soil_saturation_output, file= &
                & io%output_directory//'soil_saturation.bin', status='REPLACE', recl=record_length, &
                & form='UNFORMATTED', access='DIRECT')

            if (io%write_total_water_storage == 1) open (io_unit_total_water_storage_output, &
                & file=io%output_directory//'total_water_storage.bin', status='REPLACE', recl= &
                & record_length, form='UNFORMATTED', access='DIRECT')

            if (io%write_flooded_level == 1) open (io_unit_hand_output, file= &
                & io%output_directory//'flooded_level.bin', status='REPLACE', recl=record_length, &
                & form='UNFORMATTED', access='DIRECT')

            if (io%write_evapotranspiration == 1) open (io_unit_et_output, file= &
                & io%output_directory//'evapotranspiration.bin', status='REPLACE', recl= &
                & record_length, form='UNFORMATTED', access='DIRECT')

            if (io%write_interception_evaporation == 1) open (io_unit_interception_et_output, file= &
                & io%output_directory//'interception_evaporation.bin', status='REPLACE', recl= &
                & record_length, form='UNFORMATTED', access='DIRECT')

            if (io%write_soil_vegetation_evapotranspiration == 1) open (io_unit_soil_vegetation_et_output, file= &
                & io%output_directory//'soil_vegetation_evapotranspiration.bin', status='REPLACE', &
                & recl=record_length, form='UNFORMATTED', access='DIRECT')

            if (io%write_open_water_evaporation == 1) open (io_unit_open_water_et_output, file= &
                & io%output_directory//'open_water_evaporation.bin', status='REPLACE', recl= &
                & record_length, form='UNFORMATTED', access='DIRECT')

            if (io%write_water_hru_evaporation == 1) open (io_unit_water_hru_et_output, file= &
                & io%output_directory//'water_hru_evaporation.bin', status='REPLACE', recl= &
                & record_length, form='UNFORMATTED', access='DIRECT')

            if (io%write_potential_open_water_evaporation == 1) &
                & open (io_unit_potential_open_water_et_output, file= &
                & io%output_directory//'potential_open_water_evaporation.bin', status='REPLACE', &
                & recl=record_length, form='UNFORMATTED', access='DIRECT')

            if (io%write_surface_water == 1) open (io_unit_surface_water_output, file= &
                & io%output_directory//'surface_water.bin', status='REPLACE', recl=record_length, &
                & form='UNFORMATTED', access='DIRECT')

            if (io%write_groundwater_storage == 1) open (io_unit_groundwater_storage_output, &
                & file=io%output_directory//'groundwater_storage.bin', status='REPLACE', recl= &
                & record_length, form='UNFORMATTED', access='DIRECT')

            if (io%write_subsurface_storage == 1) open (io_unit_subsurface_storage_output, file= &
                & io%output_directory//'subsurface_storage.bin', status='REPLACE', recl= &
                & record_length, form='UNFORMATTED', access='DIRECT')

            if (io%write_surface_storage == 1) open (io_unit_surface_storage_output, file= &
                & io%output_directory//'surface_storage.bin', status='REPLACE', recl=record_length, &
                & form='UNFORMATTED', access='DIRECT')

            if (io%write_interception_storage == 1) open (io_unit_interception_storage_output, &
                & file=io%output_directory//'interception_storage.bin', status='REPLACE', recl= &
                & record_length, form='UNFORMATTED', access='DIRECT')

            if (io%write_groundwater_flux == 1) open (io_unit_groundwater_flux_output, file= &
                & io%output_directory//'groundwater_flux.bin', status='REPLACE', recl=record_length, &
                & form='UNFORMATTED', access='DIRECT')

            if (io%write_subsurface_flux == 1) open (io_unit_subsurface_flux_output, file= &
                & io%output_directory//'subsurface_flux.bin', status='REPLACE', recl=record_length, &
                & form='UNFORMATTED', access='DIRECT')

            if (io%write_surface_flux == 1) open (io_unit_surface_flux_output, file= &
                & io%output_directory//'surface_flux.bin', status='REPLACE', recl=record_length, &
                & form='UNFORMATTED', access='DIRECT')

            if (io%write_flooded_area == 1) open (io_unit_flooded_area_output, file= &
                & io%output_directory//'flooded_area.bin', status='REPLACE', recl=record_length, &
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

        do i_catch = 1, basin%catchment_count
            outputs%q_river_output(i_catch) = hydraulics%previous_outer_discharge(i_catch)
            outputs%water_surface_elevation_output(i_catch) = real(hydraulics%water_surface_elevation(i_catch), real32)
            outputs%total_water_storage_output(i_catch) = real(diagnostics%total_water_storage(i_catch), real32)
            outputs%flooded_area_output(i_catch) = real(hydraulics%current_flooded_area(i_catch), real32)
            outputs%catchment_q_output(i_catch) = real(exchange%catchment_q_current(i_catch), real32)
            river_stage = real(hydraulics%water_surface_elevation(i_catch) - real(river_coefficients%stage_table(1, i_catch), &
                & real32), real32)
            outputs%hand_output(i_catch) = river_stage - real(channels%bankfull_depth(i_catch), real32)
            outputs%potential_open_water_et_output(i_catch) = real(exchange%potential_open_water_et(i_catch), real32)
        end do

        outputs%et_output = diagnostics%et%total
        outputs%interception_et_output = diagnostics%et%interception
        outputs%soil_vegetation_et_output = diagnostics%et%soil_vegetation
        outputs%open_water_et_output = diagnostics%et%open_water
        outputs%water_hru_et_output = diagnostics%et%water_hru
        outputs%soil_water_output = diagnostics%land%soil_water
        outputs%soil_saturation_output = diagnostics%land%soil_saturation
        outputs%interception_storage_output = diagnostics%land%interception_storage
        outputs%surface_storage_depth_output = diagnostics%land%surface_storage_depth
        outputs%subsurface_storage_depth_output = diagnostics%land%subsurface_storage_depth
        outputs%groundwater_storage_depth_output = diagnostics%land%groundwater_storage_depth
        outputs%surface_runoff_depth_output = diagnostics%land%surface_runoff_depth
        outputs%subsurface_runoff_depth_output = diagnostics%land%subsurface_runoff_depth
        outputs%groundwater_runoff_depth_output = diagnostics%land%groundwater_runoff_depth
        outputs%surface_water_output = diagnostics%river%surface_water
    end subroutine pack_model_outputs
end module output_io
