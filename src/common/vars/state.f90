module state

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
    implicit none
    save
    real(real64), allocatable :: connection_q(:)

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

    real(real64), allocatable :: channel_forward_volume(:)
    real(real64), allocatable :: channel_reverse_volume(:)
    ! Last applied discharge assimilation rate per catchment [m3/s], carried across timesteps.
    real(real64), allocatable :: assimilation_flow(:) ! Retained artificial lateral-flow estimate [m3/s].
    real(real64), allocatable :: assimilation_previous_error(:) ! Last observed discharge residual [m3/s].
    integer(int32), allocatable :: assimilation_observation_count(:) ! Consecutive instantaneous observations.
    real(real64), allocatable :: assimilation_sample_time(:) ! Last checked outer-step time [absolute seconds], or -1.
    real(real64), allocatable :: assimilation_requested_volume(:)
    real(real64), allocatable :: assimilation_accepted_volume(:)
    real(real64), allocatable :: assimilation_unmet_volume(:)
    real(real64), allocatable :: assimilation_added_volume(:)
    real(real64), allocatable :: assimilation_withdrawn_volume(:)
    real(real64), allocatable :: boundary_exported_volume(:)
    real(real64), allocatable :: boundary_imported_volume(:)
    real(real64), allocatable :: boundary_requested_volume(:)
    real(real64), allocatable :: boundary_accepted_volume(:)
    real(real64), allocatable :: boundary_unmet_volume(:)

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

        allocate (assimilation_flow(catchment_count))
        assimilation_flow = 0.0_real64
        allocate (assimilation_previous_error(catchment_count))
        assimilation_previous_error = 0.0_real64
        allocate (assimilation_observation_count(catchment_count))
        assimilation_observation_count = 0
        allocate (assimilation_sample_time(catchment_count))
        assimilation_sample_time = -1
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
        if (allocated(assimilation_requested_volume)) deallocate (assimilation_requested_volume)
        if (allocated(assimilation_accepted_volume)) deallocate (assimilation_accepted_volume)
        if (allocated(assimilation_unmet_volume)) deallocate (assimilation_unmet_volume)
        if (allocated(assimilation_added_volume)) deallocate (assimilation_added_volume)
        if (allocated(assimilation_withdrawn_volume)) deallocate (assimilation_withdrawn_volume)
        if (allocated(connection_q)) deallocate (connection_q)

        if (allocated(channel_forward_volume)) deallocate (channel_forward_volume)
        if (allocated(channel_reverse_volume)) deallocate (channel_reverse_volume)
        if (allocated(boundary_requested_volume)) deallocate (boundary_requested_volume)
        if (allocated(boundary_accepted_volume)) deallocate (boundary_accepted_volume)
        if (allocated(boundary_unmet_volume)) deallocate (boundary_unmet_volume)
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
        if (allocated(assimilation_flow)) deallocate (assimilation_flow)
        if (allocated(assimilation_previous_error)) deallocate (assimilation_previous_error)
        if (allocated(assimilation_observation_count)) deallocate (assimilation_observation_count)
        if (allocated(assimilation_sample_time)) deallocate (assimilation_sample_time)
        if (allocated(boundary_exported_volume)) deallocate (boundary_exported_volume, boundary_imported_volume)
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
        & boundary_count, &
        & assimilation_count)
        integer, intent(in) :: catchment_count
        integer, intent(in) :: boundary_count
        integer, intent(in) :: assimilation_count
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
        call reset_flux_volumes( &
            & boundary_count, &
            & boundary_requested_volume, &
            & boundary_accepted_volume, &
            & boundary_unmet_volume, &
            & boundary_exported_volume, &
            & boundary_imported_volume)
        call reset_flux_volumes( &
            & assimilation_count, &
            & assimilation_requested_volume, &
            & assimilation_accepted_volume, &
            & assimilation_unmet_volume, &
            & assimilation_added_volume, &
            & assimilation_withdrawn_volume)
    end subroutine reset_river_interval_diagnostics

    subroutine reset_flux_volumes( &
        & count, &
        & requested, &
        & accepted, &
        & unmet, &
        & positive, &
        & negative)
        integer, intent(in) :: count
        real(real64), allocatable, intent(inout) :: requested(:)
        real(real64), allocatable, intent(inout) :: accepted(:)
        real(real64), allocatable, intent(inout) :: unmet(:)
        real(real64), allocatable, intent(inout) :: positive(:)
        real(real64), allocatable, intent(inout) :: negative(:)
        if (allocated(requested)) then
            if (size(requested) /= count) then
                deallocate (requested)
                deallocate (accepted)
                deallocate (unmet)
                deallocate (positive)
                deallocate (negative)
            end if
        end if
        if (.not. allocated(requested)) then
            allocate (requested(count))
            allocate (accepted(count))
            allocate (unmet(count))
            allocate (positive(count))
            allocate (negative(count))
        end if
        requested = 0
        accepted = 0
        unmet = 0
        positive = 0
        negative = 0
    end subroutine reset_flux_volumes

end module state
