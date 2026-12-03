module state

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    save

    ! Sequential resistance memory carried from the preceding active HRU.
    real(real64) :: et_resistance_factor
    ! Last active HRU throughfall [mm/outer step] consumed by inertial continuity.
    real(real32), allocatable :: throughfall(:)
    ! Previous outer-step discharge [m3/s] at the historical record precision.
    real(real32), allocatable :: previous_outer_discharge(:)

    integer(int32) :: day
    integer(int32) :: month
    integer(int32) :: year
    integer(int32) :: hour
    integer(int32) :: minute
    integer(int32) :: day_of_year
    real(real64) :: julian_day

    real(real64), allocatable :: catchment_q_previous(:)
    real(real64), allocatable :: catchment_q_current(:)
    real(real64), allocatable :: capillary_flux(:, :)
    real(real64), allocatable :: soil_water_storage(:, :)
    real(real64), allocatable :: groundwater_q(:)
    real(real64), allocatable :: subsurface_q(:)
    real(real64), allocatable :: surface_q(:)
    real(real64), allocatable :: groundwater_storage(:)
    real(real64), allocatable :: subsurface_storage(:)
    real(real64), allocatable :: surface_storage(:)
    real(real64), allocatable :: total_water_storage(:)
    real(real64), allocatable :: floodplain_infiltration(:)
    real(real64), allocatable :: interception_storage(:, :)
    real(real64), allocatable :: evapotranspiration(:, :)
    real(real64), allocatable :: open_water_evaporation_q(:)
    real(real64), allocatable :: potential_open_water_et(:)
    real(real64), allocatable :: potential_top_radiation_et(:)
    real(real64), allocatable :: potential_surface_radiation_et(:)

    real(real64), allocatable :: incoming_q_previous(:)
    real(real64), allocatable :: outgoing_q_previous(:)
    real(real64), allocatable :: incoming_q_current(:)
    real(real64), allocatable :: outgoing_q_current(:)
    real(real64), allocatable :: incoming_groundwater_fraction_current(:)
    real(real64), allocatable :: incoming_subsurface_fraction_current(:)
    real(real64), allocatable :: incoming_surface_fraction_current(:)
    real(real64), allocatable :: outgoing_groundwater_fraction_current(:)
    real(real64), allocatable :: outgoing_subsurface_fraction_current(:)
    real(real64), allocatable :: outgoing_surface_fraction_current(:)
    real(real64), allocatable :: groundwater_routing_volume(:)
    real(real64), allocatable :: subsurface_routing_volume(:)
    real(real64), allocatable :: surface_routing_volume(:)
    real(real64), allocatable :: incoming_q_boundary(:, :)
    real(real64), allocatable :: outgoing_q_boundary(:, :)
    real(real64), allocatable :: initial_river_q(:, :)
    real(real64), allocatable :: flow_velocity(:)
    real(real64), allocatable :: incoming_groundwater_fraction_previous(:)
    real(real64), allocatable :: incoming_subsurface_fraction_previous(:)
    real(real64), allocatable :: incoming_surface_fraction_previous(:)
    real(real64), allocatable :: outgoing_groundwater_fraction_previous(:)
    real(real64), allocatable :: outgoing_subsurface_fraction_previous(:)
    real(real64), allocatable :: outgoing_surface_fraction_previous(:)

    real(real64), allocatable :: inertial_q(:)
    real(real64), allocatable :: upstream_q(:)
    real(real64), allocatable :: current_water_volume(:)
    real(real64), allocatable :: previous_water_volume(:)
    real(real64), allocatable :: current_flooded_area(:)
    real(real64), allocatable :: water_depth(:)
    real(real64), allocatable :: water_surface_elevation(:)
    real(real64), allocatable :: face_q(:)
    real(real64), allocatable :: neighbor_q(:)
    integer(int32), allocatable :: stage_table_index(:)
    real(real64), allocatable :: grace_total_water_storage(:)

    real(real32), allocatable :: q_river_output(:)
    real(real32), allocatable :: water_surface_elevation_output(:)
    real(real32), allocatable :: total_water_storage_output(:)
    real(real32), allocatable :: flooded_area_output(:)
    real(real32), allocatable :: hand_output(:)
    real(real32), allocatable :: incremental_q_output(:)
    real(real32), allocatable :: et_output(:)
    real(real32), allocatable :: groundwater_q_output(:)
    real(real32), allocatable :: soil_saturation_output(:)
    real(real32), allocatable :: interception_et_output(:)
    real(real32), allocatable :: soil_vegetation_et_output(:)
    real(real32), allocatable :: open_water_et_output(:)
    real(real32), allocatable :: water_hru_et_output(:)
    real(real32), allocatable :: potential_open_water_et_output(:)
    real(real32), allocatable :: soil_water_output(:)
    real(real32), allocatable :: capillary_water_output(:)
    real(real32), allocatable :: interception_storage_output(:)
    real(real32), allocatable :: surface_storage_depth_output(:)
    real(real32), allocatable :: subsurface_storage_depth_output(:)
    real(real32), allocatable :: groundwater_storage_depth_output(:)
    real(real32), allocatable :: surface_runoff_depth_output(:)
    real(real32), allocatable :: subsurface_runoff_depth_output(:)
    real(real32), allocatable :: groundwater_runoff_depth_output(:)
    real(real32), allocatable :: surface_water_output(:)
    real(real32), allocatable :: catchment_q_output(:)

    real(real64), allocatable :: boundary_discharge_value(:)
    real(real64), allocatable :: boundary_stage_value(:)
    real(real64), allocatable :: channel_forward_volume(:)
    real(real64), allocatable :: channel_reverse_volume(:)
    real(real64), allocatable :: requested_volume(:)
    real(real64), allocatable :: accepted_volume(:)
    real(real64), allocatable :: unmet_volume(:)
    logical, allocatable :: boundary_discharge_active(:)
    logical, allocatable :: boundary_stage_active(:)

contains

    subroutine allocate_state( &
        & catchment_count, &
        & hru_count, &
        & max_muskingum_reach_count, &
        & muskingum_substep_count)
        integer(int32), intent(in) :: catchment_count
        integer(int32), intent(in) :: hru_count
        integer(int32), intent(in) :: muskingum_substep_count
        integer(int32), intent(in) :: max_muskingum_reach_count

        allocate (catchment_q_previous(catchment_count))
        allocate (catchment_q_current(catchment_count))
        allocate (capillary_flux(catchment_count, hru_count))
        allocate (soil_water_storage(catchment_count, hru_count))
        allocate (groundwater_q(catchment_count))
        allocate (subsurface_q(catchment_count))
        allocate (surface_q(catchment_count))
        allocate (groundwater_storage(catchment_count))
        allocate (subsurface_storage(catchment_count))
        allocate (surface_storage(catchment_count))
        allocate (total_water_storage(catchment_count))
        allocate (floodplain_infiltration(catchment_count))
        allocate (interception_storage(catchment_count, hru_count))
        allocate (evapotranspiration(catchment_count, hru_count))
        allocate (open_water_evaporation_q(catchment_count))
        allocate (potential_open_water_et(catchment_count))
        allocate (potential_top_radiation_et(catchment_count))
        allocate (potential_surface_radiation_et(catchment_count))

        allocate (initial_river_q(catchment_count, &
            & max_muskingum_reach_count + 1))
        allocate (incoming_q_boundary(catchment_count + 1, muskingum_substep_count + 1))
        allocate (outgoing_q_boundary(catchment_count + 1, muskingum_substep_count + 1))
        allocate (incoming_q_previous(catchment_count + 1))
        allocate (outgoing_q_previous(catchment_count))
        allocate (incoming_q_current(catchment_count + 1))
        allocate (outgoing_q_current(catchment_count))
        allocate (incoming_groundwater_fraction_current(catchment_count + 1))
        allocate (incoming_subsurface_fraction_current(catchment_count + 1))
        allocate (incoming_surface_fraction_current(catchment_count + 1))
        allocate (outgoing_groundwater_fraction_current(catchment_count + 1))
        allocate (outgoing_subsurface_fraction_current(catchment_count + 1))
        allocate (outgoing_surface_fraction_current(catchment_count + 1))
        allocate (groundwater_routing_volume(catchment_count))
        allocate (subsurface_routing_volume(catchment_count))
        allocate (surface_routing_volume(catchment_count))
        allocate (flow_velocity(catchment_count))
        allocate (incoming_groundwater_fraction_previous(catchment_count + 1))
        allocate (incoming_subsurface_fraction_previous(catchment_count + 1))
        allocate (incoming_surface_fraction_previous(catchment_count + 1))
        allocate (outgoing_groundwater_fraction_previous(catchment_count))
        allocate (outgoing_subsurface_fraction_previous(catchment_count))
        allocate (outgoing_surface_fraction_previous(catchment_count))

        allocate (inertial_q(catchment_count))
        allocate (upstream_q(3))
        allocate (current_water_volume(catchment_count))
        allocate (previous_water_volume(catchment_count))
        allocate (current_flooded_area(catchment_count))
        allocate (water_depth(catchment_count))
        allocate (water_surface_elevation(catchment_count))
        allocate (face_q(catchment_count))
        ! Reserved lateral-flow slot in the legacy binary restart payload.
        face_q = 0
        allocate (neighbor_q(catchment_count))
        allocate (stage_table_index(catchment_count))
        allocate (grace_total_water_storage(catchment_count))

        allocate (throughfall(catchment_count))
        allocate (previous_outer_discharge(catchment_count))
        allocate (q_river_output(catchment_count))
        allocate (water_surface_elevation_output(catchment_count))
        allocate (flooded_area_output(catchment_count))
        allocate (total_water_storage_output(catchment_count))
        allocate (hand_output(catchment_count))
        allocate (incremental_q_output(catchment_count))
        allocate (et_output(catchment_count))
        allocate (interception_et_output(catchment_count))
        allocate (water_hru_et_output(catchment_count))
        allocate (soil_vegetation_et_output(catchment_count))
        allocate (open_water_et_output(catchment_count))
        allocate (potential_open_water_et_output(catchment_count))
        allocate (soil_water_output(catchment_count))
        allocate (interception_storage_output(catchment_count))
        allocate (capillary_water_output(catchment_count))
        allocate (groundwater_storage_depth_output(catchment_count))
        allocate (surface_storage_depth_output(catchment_count))
        allocate (subsurface_storage_depth_output(catchment_count))
        allocate (groundwater_runoff_depth_output(catchment_count))
        allocate (surface_runoff_depth_output(catchment_count))
        allocate (subsurface_runoff_depth_output(catchment_count))
        allocate (catchment_q_output(catchment_count))
        allocate (surface_water_output(catchment_count))
        allocate (groundwater_q_output(catchment_count))
        allocate (soil_saturation_output(catchment_count))
    end subroutine allocate_state

    subroutine deallocate_state

        if (allocated(boundary_discharge_value)) deallocate (boundary_discharge_value)
        if (allocated(boundary_stage_value)) deallocate (boundary_stage_value)
        if (allocated(channel_forward_volume)) deallocate (channel_forward_volume)
        if (allocated(channel_reverse_volume)) deallocate (channel_reverse_volume)
        if (allocated(requested_volume)) deallocate (requested_volume)
        if (allocated(accepted_volume)) deallocate (accepted_volume)
        if (allocated(unmet_volume)) deallocate (unmet_volume)
        if (allocated(boundary_discharge_active)) deallocate (boundary_discharge_active)
        if (allocated(boundary_stage_active)) deallocate (boundary_stage_active)
        if (allocated(soil_saturation_output)) deallocate (soil_saturation_output)
        if (allocated(groundwater_q_output)) deallocate (groundwater_q_output)
        if (allocated(surface_water_output)) deallocate (surface_water_output)
        if (allocated(catchment_q_output)) deallocate (catchment_q_output)
        if (allocated(subsurface_runoff_depth_output)) deallocate (subsurface_runoff_depth_output)
        if (allocated(surface_runoff_depth_output)) deallocate (surface_runoff_depth_output)
        if (allocated(groundwater_runoff_depth_output)) deallocate (groundwater_runoff_depth_output)
        if (allocated(subsurface_storage_depth_output)) deallocate (subsurface_storage_depth_output)
        if (allocated(surface_storage_depth_output)) deallocate (surface_storage_depth_output)
        if (allocated(groundwater_storage_depth_output)) &
            & deallocate (groundwater_storage_depth_output)
        if (allocated(capillary_water_output)) deallocate (capillary_water_output)
        if (allocated(interception_storage_output)) deallocate (interception_storage_output)
        if (allocated(soil_water_output)) deallocate (soil_water_output)
        if (allocated(potential_open_water_et_output)) deallocate (potential_open_water_et_output)
        if (allocated(open_water_et_output)) deallocate (open_water_et_output)
        if (allocated(soil_vegetation_et_output)) deallocate (soil_vegetation_et_output)
        if (allocated(water_hru_et_output)) deallocate (water_hru_et_output)
        if (allocated(interception_et_output)) deallocate (interception_et_output)
        if (allocated(et_output)) deallocate (et_output)
        if (allocated(incremental_q_output)) deallocate (incremental_q_output)
        if (allocated(hand_output)) deallocate (hand_output)
        if (allocated(total_water_storage_output)) deallocate (total_water_storage_output)
        if (allocated(flooded_area_output)) deallocate (flooded_area_output)
        if (allocated(water_surface_elevation_output)) deallocate (water_surface_elevation_output)
        if (allocated(throughfall)) deallocate (throughfall)
        if (allocated(previous_outer_discharge)) deallocate (previous_outer_discharge)
        if (allocated(q_river_output)) deallocate (q_river_output)
        if (allocated(grace_total_water_storage)) deallocate (grace_total_water_storage)
        if (allocated(stage_table_index)) deallocate (stage_table_index)
        if (allocated(neighbor_q)) deallocate (neighbor_q)
        if (allocated(face_q)) deallocate (face_q)
        if (allocated(water_surface_elevation)) deallocate (water_surface_elevation)
        if (allocated(water_depth)) deallocate (water_depth)
        if (allocated(current_flooded_area)) deallocate (current_flooded_area)
        if (allocated(previous_water_volume)) deallocate (previous_water_volume)
        if (allocated(current_water_volume)) deallocate (current_water_volume)
        if (allocated(upstream_q)) deallocate (upstream_q)
        if (allocated(inertial_q)) deallocate (inertial_q)
        if (allocated(outgoing_surface_fraction_previous)) &
            & deallocate (outgoing_surface_fraction_previous)
        if (allocated(outgoing_subsurface_fraction_previous)) &
            & deallocate (outgoing_subsurface_fraction_previous)
        if (allocated(outgoing_groundwater_fraction_previous)) &
            & deallocate (outgoing_groundwater_fraction_previous)
        if (allocated(incoming_surface_fraction_previous)) &
            & deallocate (incoming_surface_fraction_previous)
        if (allocated(incoming_subsurface_fraction_previous)) &
            & deallocate (incoming_subsurface_fraction_previous)
        if (allocated(incoming_groundwater_fraction_previous)) &
            & deallocate (incoming_groundwater_fraction_previous)
        if (allocated(flow_velocity)) deallocate (flow_velocity)
        if (allocated(surface_routing_volume)) deallocate (surface_routing_volume)
        if (allocated(subsurface_routing_volume)) deallocate (subsurface_routing_volume)
        if (allocated(groundwater_routing_volume)) deallocate (groundwater_routing_volume)
        if (allocated(outgoing_surface_fraction_current)) &
            & deallocate (outgoing_surface_fraction_current)
        if (allocated(outgoing_subsurface_fraction_current)) &
            & deallocate (outgoing_subsurface_fraction_current)
        if (allocated(outgoing_groundwater_fraction_current)) &
            & deallocate (outgoing_groundwater_fraction_current)
        if (allocated(incoming_surface_fraction_current)) &
            & deallocate (incoming_surface_fraction_current)
        if (allocated(incoming_subsurface_fraction_current)) &
            & deallocate (incoming_subsurface_fraction_current)
        if (allocated(incoming_groundwater_fraction_current)) &
            & deallocate (incoming_groundwater_fraction_current)
        if (allocated(outgoing_q_current)) deallocate (outgoing_q_current)
        if (allocated(incoming_q_current)) deallocate (incoming_q_current)
        if (allocated(outgoing_q_previous)) deallocate (outgoing_q_previous)
        if (allocated(incoming_q_previous)) deallocate (incoming_q_previous)
        if (allocated(outgoing_q_boundary)) deallocate (outgoing_q_boundary)
        if (allocated(incoming_q_boundary)) deallocate (incoming_q_boundary)
        if (allocated(initial_river_q)) deallocate (initial_river_q)
        if (allocated(potential_surface_radiation_et)) deallocate (potential_surface_radiation_et)
        if (allocated(potential_top_radiation_et)) deallocate (potential_top_radiation_et)
        if (allocated(potential_open_water_et)) deallocate (potential_open_water_et)
        if (allocated(evapotranspiration)) deallocate (evapotranspiration)
        if (allocated(interception_storage)) deallocate (interception_storage)
        if (allocated(open_water_evaporation_q)) deallocate (open_water_evaporation_q)
        if (allocated(floodplain_infiltration)) deallocate (floodplain_infiltration)
        if (allocated(total_water_storage)) deallocate (total_water_storage)
        if (allocated(surface_storage)) deallocate (surface_storage)
        if (allocated(subsurface_storage)) deallocate (subsurface_storage)
        if (allocated(groundwater_storage)) deallocate (groundwater_storage)
        if (allocated(surface_q)) deallocate (surface_q)
        if (allocated(subsurface_q)) deallocate (subsurface_q)
        if (allocated(groundwater_q)) deallocate (groundwater_q)
        if (allocated(soil_water_storage)) deallocate (soil_water_storage)
        if (allocated(capillary_flux)) deallocate (capillary_flux)
        if (allocated(catchment_q_current)) deallocate (catchment_q_current)
        if (allocated(catchment_q_previous)) deallocate (catchment_q_previous)
    end subroutine deallocate_state

    subroutine reset_river_interval_diagnostics( &
        & catchment_count, &
        & boundary_count)
        integer, intent(in) :: catchment_count
        integer, intent(in) :: boundary_count
        if (allocated(boundary_discharge_value)) then
            if (size(boundary_discharge_value) /= catchment_count) deallocate (boundary_discharge_value)
        end if
        if (.not. allocated(boundary_discharge_value)) allocate (boundary_discharge_value(catchment_count))
        boundary_discharge_value = 0
        if (allocated(boundary_stage_value)) then
            if (size(boundary_stage_value) /= catchment_count) deallocate (boundary_stage_value)
        end if
        if (.not. allocated(boundary_stage_value)) allocate (boundary_stage_value(catchment_count))
        boundary_stage_value = 0
        if (allocated(channel_forward_volume)) then
            if (size(channel_forward_volume) /= catchment_count) deallocate (channel_forward_volume)
        end if
        if (.not. allocated(channel_forward_volume)) allocate (channel_forward_volume(catchment_count))
        channel_forward_volume = 0
        if (allocated(channel_reverse_volume)) then
            if (size(channel_reverse_volume) /= catchment_count) deallocate (channel_reverse_volume)
        end if
        if (.not. allocated(channel_reverse_volume)) allocate (channel_reverse_volume(catchment_count))
        channel_reverse_volume = 0
        if (allocated(requested_volume)) then
            if (size(requested_volume) /= boundary_count) deallocate (requested_volume)
        end if
        if (.not. allocated(requested_volume)) allocate (requested_volume(boundary_count))
        requested_volume = 0
        if (allocated(accepted_volume)) then
            if (size(accepted_volume) /= boundary_count) deallocate (accepted_volume)
        end if
        if (.not. allocated(accepted_volume)) allocate (accepted_volume(boundary_count))
        accepted_volume = 0
        if (allocated(unmet_volume)) then
            if (size(unmet_volume) /= boundary_count) deallocate (unmet_volume)
        end if
        if (.not. allocated(unmet_volume)) allocate (unmet_volume(boundary_count))
        unmet_volume = 0
        if (allocated(boundary_discharge_active)) then
            if (size(boundary_discharge_active) /= catchment_count) deallocate (boundary_discharge_active)
        end if
        if (.not. allocated(boundary_discharge_active)) allocate (boundary_discharge_active(catchment_count))
        boundary_discharge_active = .false.
        if (allocated(boundary_stage_active)) then
            if (size(boundary_stage_active) /= catchment_count) deallocate (boundary_stage_active)
        end if
        if (.not. allocated(boundary_stage_active)) allocate (boundary_stage_active(catchment_count))
        boundary_stage_active = .false.
    end subroutine reset_river_interval_diagnostics

end module state
