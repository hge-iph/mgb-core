module hotstart_io
    use config, only: lateral_connections_enabled
    use state, only: connection_q

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64, iostat_end, iostat_eor
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    implicit none
    private
    public :: read_hotstart, read_hotstart_schedule, write_hotstart

    character(*), parameter :: state_version = 'MGB_CONNECTION_STATE_V1'
    character(*), parameter :: state_header = &
        & 'connection_id from to mode width_m distance_m manning_n sill_elevation_m discharge_m3_s'

contains

    subroutine read_hotstart_schedule
        use config, only: &
            & io_unit_hotstart_list, &
            & hotstart_write_schedule, &
            & input_directory, &
            & timestep_count

        implicit none

        integer(int32) :: i_step

        open (io_unit_hotstart_list, file=input_directory//'hotstart_schedule.txt', status='OLD', action='READ')
        hotstart_write_schedule = 0
        do i_step = 1, timestep_count
            read (io_unit_hotstart_list, *) hotstart_write_schedule(i_step)
        end do
        close (io_unit_hotstart_list)
    end subroutine read_hotstart_schedule

    subroutine read_hotstart
        use date_time, only: format_date_string
        use config, only: &
            & catchment_count, &
            & hotstart_input_directory, &
            & hru_count, &
            & io_unit_inertial_hotstart, &
            & io_unit_water_balance_hotstart
        use forcing, only: air_temperature
        use parameters, only: muskingum_reach_count
        use state, only: &
            & catchment_q_current, &
            & current_flooded_area, &
            & current_water_volume, &
            & day, &
            & face_q, &
            & groundwater_storage, &
            & hour, &
            & incoming_q_current, &
            & inertial_q, &
            & initial_river_q, &
            & interception_storage, &
            & minute, &
            & month, &
            & neighbor_q, &
            & previous_water_volume, &
            & stage_table_index, &
            & water_depth, &
            & water_surface_elevation, &
            & outgoing_q_current, &
            & soil_water_storage, &
            & subsurface_storage, &
            & surface_storage, &
            & year

        implicit none
        integer(int32) :: i_catch
        integer(int32) :: i_hru
        integer(int32) :: record_length
        integer(int32) :: state_index
        integer(int32) :: state_variable_count
        integer(int32) :: reach_index
        real(real32), allocatable :: hotstart_water_balance_vector(:)
        real(real64), allocatable :: inertial_state_vector(:)
        character(len=10) :: hotstart_filename
        logical :: file_exists

        state_variable_count = catchment_count*hru_count
        state_variable_count = state_variable_count + 6*catchment_count
        state_variable_count = state_variable_count + catchment_count*hru_count
        state_variable_count = state_variable_count + sum(muskingum_reach_count) + catchment_count
        state_variable_count = state_variable_count + catchment_count
        !
        allocate (hotstart_water_balance_vector(state_variable_count))
        inquire (iolength=record_length) hotstart_water_balance_vector

        !Set the current datestring to read file (skipping minute)
        hotstart_filename = format_date_string(year, month, day, hour)

        !Check if the hotstart exists
        inquire (file=hotstart_input_directory//'runoff_state_'//trim(hotstart_filename)//'.bin', exist=file_exists)
        if (.not. file_exists) then
            write (*, *) 'A problem occurred when reading runoff_state_'// &
                & trim(hotstart_filename)//'.bin. File does not exist, simulation aborted.'
            error stop 'Missing water balance hotstart file'
        end if

        write (*, *)
        write (*, *) 'Reading Water Balance State Variables for: ', hotstart_filename

        open (io_unit_water_balance_hotstart, file=hotstart_input_directory//'runoff_state_'//trim(hotstart_filename)//'.bin', &
            & status='old', recl=record_length, form='UNFORMATTED', access='DIRECT')

        read (io_unit_water_balance_hotstart, rec=1) (hotstart_water_balance_vector(state_index), &
            & state_index=1, state_variable_count)
        ! Reading state variables:

        state_index = 0
        do i_catch = 1, catchment_count
            do i_hru = 1, hru_count
                state_index = state_index + 1
                soil_water_storage(i_catch, i_hru) = real(hotstart_water_balance_vector(state_index), real64)
                !Reading Soil Moisture
            end do
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            groundwater_storage(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
            !Reading water in baseflow reservoir
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            subsurface_storage(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
            !Reading water in subsurface reservoir
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            surface_storage(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
            !Reading water surface volume
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            air_temperature(i_catch) = hotstart_water_balance_vector(state_index)
            !Reading Temperature
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            incoming_q_current(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
            !Reading Flow entering into the catchment
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            outgoing_q_current(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
            !Reading Flow going out of catchment
        end do
        do i_catch = 1, catchment_count
            do i_hru = 1, hru_count
                state_index = state_index + 1
                interception_storage(i_catch, i_hru) = real(hotstart_water_balance_vector(state_index), real64)
                !Reading Canopy interception volume
            end do
        end do
        do i_catch = 1, catchment_count
            do reach_index = 1, muskingum_reach_count(i_catch) + 1
                state_index = state_index + 1
                initial_river_q(i_catch, reach_index) = real(hotstart_water_balance_vector(state_index), real64)
                !Reading Canopy interception volume
            end do
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            catchment_q_current(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
            !Reading Runoff generation at each cell
        end do

        close (io_unit_water_balance_hotstart)
        deallocate (hotstart_water_balance_vector)

        state_variable_count = (9*catchment_count)
        ! Variables from inertial routing
        allocate (inertial_state_vector(state_variable_count))
        inquire (iolength=record_length) inertial_state_vector

        write (*, *) 'Reading Hydraulic State Variables for: ', hotstart_filename
        write (*, *)

        open (io_unit_inertial_hotstart, file=hotstart_input_directory//'inertial_state_'//trim(hotstart_filename)//'.bin', &
            & status='old', recl=record_length, form='UNFORMATTED', access='DIRECT')
        read (io_unit_inertial_hotstart, rec=1) (inertial_state_vector(state_index), state_index=1, state_variable_count)
        ! Reading state variables:

        state_index = 0
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            inertial_q(i_catch) = inertial_state_vector(state_index)
            !Streamflow at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            water_depth(i_catch) = inertial_state_vector(state_index)
            !Water depth at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            water_surface_elevation(i_catch) = inertial_state_vector(state_index)
            !Water elevation at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            previous_water_volume(i_catch) = inertial_state_vector(state_index)
            !Previous Water storage at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            current_water_volume(i_catch) = inertial_state_vector(state_index)
            !Actual Water storage at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            current_flooded_area(i_catch) = inertial_state_vector(state_index)
            !Flooded Area at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            stage_table_index(i_catch) = int(inertial_state_vector(state_index))
            !Index of Volume level at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            face_q(i_catch) = inertial_state_vector(state_index)
            !Streamflow coming (or leaving) the catchment through connections
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            neighbor_q(i_catch) = inertial_state_vector(state_index)
            !Updated flow for interconnections (signal can be positive or negative)
        end do

        deallocate (inertial_state_vector)
        close (io_unit_inertial_hotstart)

        call controller_checkpoint( &
            & hotstart_filename, &
            & .false.)
        if (lateral_connections_enabled == 1) call read_connection_state( &
            & hotstart_input_directory, hotstart_filename, connection_q)
    end subroutine read_hotstart

    subroutine write_hotstart
        use date_time, only: &
            & convert_julian_day_to_calendar, &
            & format_date_string
        use config, only: &
            & catchment_count, &
            & hotstart_input_directory, &
            & hru_count, &
            & io_unit_inertial_hotstart, &
            & io_unit_water_balance_hotstart, &
            & hotstart_write_mode
        use forcing, only: air_temperature
        use parameters, only: muskingum_reach_count
        use state, only: &
            & catchment_q_current, &
            & current_flooded_area, &
            & current_water_volume, &
            & day, &
            & face_q, &
            & groundwater_storage, &
            & hour, &
            & incoming_q_current, &
            & inertial_q, &
            & initial_river_q, &
            & interception_storage, &
            & julian_day, &
            & minute, &
            & month, &
            & neighbor_q, &
            & previous_water_volume, &
            & stage_table_index, &
            & water_depth, &
            & water_surface_elevation, &
            & outgoing_q_current, &
            & soil_water_storage, &
            & subsurface_storage, &
            & surface_storage, &
            & year

        implicit none
        integer(int32) :: i_catch
        integer(int32) :: i_hru
        integer(int32) :: record_length
        integer(int32) :: state_index
        integer(int32) :: state_variable_count
        integer(int32) :: reach_index
        real(real32), allocatable :: hotstart_water_balance_vector(:)
        real(real64), allocatable :: inertial_state_vector(:)
        character(len=10) :: hotstart_filename

        state_variable_count = catchment_count*hru_count
        state_variable_count = state_variable_count + 6*catchment_count
        state_variable_count = state_variable_count + catchment_count*hru_count
        state_variable_count = state_variable_count + sum(muskingum_reach_count) + catchment_count
        state_variable_count = state_variable_count + catchment_count
        !

        ! For option 1, model state variables are saved only at the end of simulation
        ! (state_index.e. They will allow starting the MGB one timestep after the end date)
        if (hotstart_write_mode == 1) then

            ! compute calendar date
            call convert_julian_day_to_calendar( &
                & julian_day, &
                & year, &
                & month, &
                & day, &
                & hour, &
                & minute)

            ! For option 2, check if the current timestep is flagged to save MGB initial
            ! conditions for the beginning of each time step.
            ! For option 3, model state variables will be saved for the beginning of each time
            ! step,
            ! and also for the end of simulation. hotstart_write_mode will be automatically set to
            ! 1
            ! at the end of simulation
        end if

        !Set the current datestring to save file (skipping minute)
        hotstart_filename = format_date_string(year, month, day, hour)

        allocate (hotstart_water_balance_vector(state_variable_count))
        inquire (iolength=record_length) hotstart_water_balance_vector

        open (io_unit_water_balance_hotstart, file=hotstart_input_directory//'runoff_state_'//trim(hotstart_filename)//'.bin', &
            & status='unknown', recl=record_length, form='UNFORMATTED', access='DIRECT')

        write (*, *) 'Writing Water Balance State Variables for: ', hotstart_filename

        ! Writing state variables:
        state_index = 0
        do i_catch = 1, catchment_count
            do i_hru = 1, hru_count
                state_index = state_index + 1
                hotstart_water_balance_vector(state_index) = real(soil_water_storage(i_catch, i_hru), real32)
                !Soil Water for each HRU
            end do
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = real(groundwater_storage(i_catch), real32)
            !Reservoir Volume for baseflow
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = real(subsurface_storage(i_catch), real32)
            !Reservoir Volume for subsurface flow
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = real(surface_storage(i_catch), real32)
            !Reservoir Volume for surface flow
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = air_temperature(i_catch)
            !Temperature in previous time step
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = real(incoming_q_current(i_catch), real32)
            !Streamflow at upstream of catchments
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = real(outgoing_q_current(i_catch), real32)
            !Streamflow at downstream of catchments
        end do
        do i_catch = 1, catchment_count
            do i_hru = 1, hru_count
                state_index = state_index + 1
                hotstart_water_balance_vector(state_index) = real(interception_storage(i_catch, i_hru), real32)
                !Intercepted water stored on canopy reservoir
            end do
        end do
        do i_catch = 1, catchment_count
            do reach_index = 1, muskingum_reach_count(i_catch) + 1
                state_index = state_index + 1
                hotstart_water_balance_vector(state_index) = real(initial_river_q(i_catch, reach_index), real32)
            end do
        end do
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = real(catchment_q_current(i_catch), real32)
            !Runoff generated at catchment
        end do

        write (io_unit_water_balance_hotstart, rec=1) &
            & (hotstart_water_balance_vector(state_index), state_index=1, state_variable_count)
        deallocate (hotstart_water_balance_vector)

        close (io_unit_water_balance_hotstart)

        state_variable_count = (9*catchment_count)
        ! Variables from inertial routing

        write (*, *) 'Writing Hydraulic State Variables for: ', hotstart_filename
        ! Values below are stored as real64.

        allocate (inertial_state_vector(state_variable_count))
        inquire (iolength=record_length) inertial_state_vector

        open (io_unit_inertial_hotstart, file=hotstart_input_directory//'inertial_state_'//trim(hotstart_filename)//'.bin', &
            & status='unknown', recl=record_length, form='UNFORMATTED', access='DIRECT')

        state_index = 0
        do i_catch = 1, catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = inertial_q(i_catch)
            !Streamflow at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = water_depth(i_catch)
            !Water depth at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = water_surface_elevation(i_catch)
            !Water elevation at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = previous_water_volume(i_catch)
            !Previous Water storage at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = current_water_volume(i_catch)
            !Actual Water storage at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = current_flooded_area(i_catch)
            !Flooded Area at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = real(stage_table_index(i_catch), real64)
            !index of Volume level at catchment (i_catch)
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = face_q(i_catch)
            !Streamflow coming (or leaving) the catchment through connections
        end do

        do i_catch = 1, catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = neighbor_q(i_catch)
            !Updated flow for interconnections (signal can be positive or negative)
        end do

        write (io_unit_inertial_hotstart, rec=1) (inertial_state_vector(state_index), state_index=1, state_variable_count)

        deallocate (inertial_state_vector)
        close (io_unit_inertial_hotstart)

        call controller_checkpoint( &
            & hotstart_filename, &
            & .true.)
        if (lateral_connections_enabled == 1) call write_connection_state( &
            & hotstart_input_directory, hotstart_filename, connection_q)
    end subroutine write_hotstart

    subroutine controller_checkpoint( &
        & timestamp, &
        & writing)
        use config, only: &
            & assimilation_enabled, &
            & hotstart_input_directory
        use forcing, only: &
            & assimilation_id, &
            & assimilation_catchment, &
            & assimilation_index_by_catchment
        use state, only: &
            & assimilation_flow, &
            & assimilation_previous_error, &
            & assimilation_observation_count, &
            & assimilation_sample_time
        use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
        use, intrinsic :: iso_fortran_env, only: iostat_end
        character(*), intent(in) :: timestamp
        logical, intent(in) :: writing
        character(:), allocatable :: path
        character(64) :: id
        character(512) :: line
        character(64) :: extra
        real(real64) :: flow
        real(real64) :: previous_error
        real(real64) :: saved_count
        real(real64) :: sample_time
        integer :: unit
        integer :: status
        integer :: site
        integer :: cell
        logical :: exists
        logical :: has_sites
        logical :: versioned
        logical :: has_records
        logical, allocatable :: restored(:)

        path = hotstart_input_directory//'assimilation_state_'//timestamp//'.txt'
        inquire (file=path, exist=exists)
        has_sites = .false.
        if (assimilation_enabled == 1) has_sites = any(assimilation_index_by_catchment > 0)
        if (writing) then
            if (.not. has_sites .and. .not. exists) return
            open (newunit=unit, file=path, status='replace', action='write')
            write (unit, '(a)') 'MGB_ASSIMILATION_STATE_V1'
            if (has_sites) then
                do site = 1, size(assimilation_id)
                    cell = assimilation_catchment(site)
                    if (assimilation_index_by_catchment(cell) /= site) cycle
                    write (unit, '(a,1x,i0,2(1x,es25.17e3),1x,i0,1x,es25.17e3)') trim(assimilation_id(site)), cell, &
                        & assimilation_flow(cell), assimilation_previous_error(cell), &
                        & assimilation_observation_count(cell), assimilation_sample_time(cell)
                end do
            end if
        else
            assimilation_flow = 0
            assimilation_previous_error = 0
            assimilation_observation_count = 0
            assimilation_sample_time = -1
            if (.not. exists .or. .not. has_sites) return
            allocate (restored(size(assimilation_id)))
            restored = .false.
            versioned = .false.
            has_records = .false.
            open (newunit=unit, file=path, status='old', action='read')
            do
                read (unit, '(a)', iostat=status) line
                if (status == iostat_end) exit
                if (status /= 0) error stop 'Cannot read assimilation hot start'
                line = adjustl(line)
                if (len_trim(line) == 0) cycle
                if (trim(line) == 'MGB_ASSIMILATION_STATE_V1') then
                    if (versioned .or. has_records) error stop 'Misplaced assimilation hot-start header'
                    versioned = .true.
                    cycle
                end if
                if (index(line, 'MGB_ASSIMILATION_STATE_') == 1) error stop 'Unknown assimilation hot-start version'
                has_records = .true.
                previous_error = 0
                saved_count = 0
                sample_time = -1
                if (versioned) then
                    read (line, *, iostat=status) id, cell, flow, previous_error, saved_count, sample_time
                    if (status /= 0) error stop 'Invalid assimilation hot-start record'
                    read (line, *, iostat=status) id, cell, flow, previous_error, saved_count, sample_time, extra
                else
                    read (line, *, iostat=status) id, cell, flow, previous_error
                    ! Earlier companions retain flow and optional PI residual without an observation window.
                    if (status == iostat_end) read (line, *, iostat=status) id, cell, flow
                    if (status /= 0) error stop 'Invalid assimilation hot-start record'
                    read (line, *, iostat=status) id, cell, flow, previous_error, extra
                end if
                if (status /= iostat_end) error stop 'Extra assimilation hot-start fields'
                if (.not. ieee_is_finite(flow)) error stop 'Nonfinite assimilation hot-start flow'
                if (.not. ieee_is_finite(previous_error)) error stop 'Nonfinite assimilation hot-start error'
                if (.not. ieee_is_finite(saved_count) .or. .not. ieee_is_finite(sample_time)) &
                    & error stop 'Nonfinite assimilation hot-start observation window'
                if (saved_count < 0 .or. saved_count > real(huge(0_int32), real64)) &
                    & error stop 'Invalid assimilation hot-start observation count'
                if (saved_count /= real(int(saved_count), real64)) error stop 'Noninteger assimilation observation count'
                if (sample_time < -1 .or. (sample_time < 0 .and. sample_time /= -1)) &
                    & error stop 'Invalid assimilation hot-start sample time'
                if (saved_count > 0 .and. sample_time < 0) error stop 'Missing assimilation hot-start sample time'
                if (cell < 1 .or. cell > size(assimilation_flow)) cycle
                site = assimilation_index_by_catchment(cell)
                if (site == 0) cycle
                if (assimilation_id(site) /= id) cycle
                if (restored(site)) error stop 'Duplicate assimilation hot-start record'
                assimilation_flow(cell) = flow
                assimilation_previous_error(cell) = previous_error
                assimilation_observation_count(cell) = int(saved_count)
                assimilation_sample_time(cell) = sample_time
                restored(site) = .true.
            end do
        end if
        close (unit)
    end subroutine controller_checkpoint

    subroutine read_connection_state( &
        & directory, &
        & date_text, &
        & face_q)
        use parameters, only: &
            & connection_count, &
            & connection_id, &
            & connection_from_catchment, &
            & connection_to_catchment, &
            & connection_mode, &
            & connection_width, &
            & connection_distance, &
            & connection_manning_n, &
            & connection_sill_elevation
        use series_io, only: count_tokens
        character(*), intent(in) :: directory
        character(*), intent(in) :: date_text
        real(real64), allocatable, intent(inout) :: face_q(:)
        integer :: input_unit
        integer :: status
        integer :: i_face
        integer :: from_catchment
        integer :: to_catchment
        integer :: mode
        character(4096) :: line
        character(4096) :: id_text
        real(real64) :: q
        real(real64) :: width
        real(real64) :: distance
        real(real64) :: manning_n
        real(real64) :: sill_elevation
        real(real64), allocatable :: discharge(:)
        logical, allocatable :: seen(:)
        logical :: found

        if (connection_count == 0) return
        open (newunit=input_unit, file=directory//'connection_state_'//trim(date_text)//'.txt', &
            & status='old', action='read', iostat=status)
        if (status /= 0) error stop 'Missing lateral connection restart companion'
        allocate (discharge(connection_count))
        allocate (seen(connection_count))
        seen = .false.
        call read_connection_state_line( &
            & input_unit, &
            & line, &
            & found)
        if (.not. found) error stop 'Missing connection restart version'
        if (trim(line) /= state_version) error stop 'Unsupported connection restart version'
        do
            call read_connection_state_line( &
                & input_unit, &
                & line, &
                & found)
            if (.not. found) exit
            if (count_tokens(line) /= 9) error stop 'Connection restart records require nine columns'
            if (scan(line, ',/*!''"') > 0) error stop 'Connection restart columns use unquoted whitespace-separated tokens'
            read (line, *, iostat=status) id_text, from_catchment, to_catchment, mode, &
                & width, distance, manning_n, sill_elevation, q
            if (status /= 0) error stop 'Invalid connection restart record'
            if (.not. all(ieee_is_finite([width, distance, manning_n, sill_elevation, q]))) &
                & error stop 'Nonfinite connection restart record'
            i_face = find_connection(id_text)
            if (i_face == 0) error stop 'Connection restart ID does not match configured connections'
            if (seen(i_face)) error stop 'Duplicate connection restart ID'
            ! Exact comparison is intentional: ES25.17E3 round-trips every real64 geometry value.
            ! Ordered endpoints bind the sign and momentum history to the configured orientation.
            if (from_catchment /= connection_from_catchment(i_face) .or. &
                & to_catchment /= connection_to_catchment(i_face) .or. mode /= connection_mode(i_face) .or. &
                & width /= connection_width(i_face) .or. distance /= connection_distance(i_face) .or. &
                & manning_n /= connection_manning_n(i_face) .or. sill_elevation /= connection_sill_elevation(i_face)) &
                & error stop 'Connection restart geometry does not match configured connection'
            seen(i_face) = .true.
            discharge(i_face) = q
        end do
        close (input_unit)
        if (.not. all(seen)) error stop 'Connection restart is missing configured IDs'
        call move_alloc(discharge, face_q)
    end subroutine read_connection_state

    subroutine write_connection_state( &
        & directory, &
        & date_text, &
        & face_q)
        use parameters, only: &
            & connection_count, &
            & connection_id, &
            & connection_from_catchment, &
            & connection_to_catchment, &
            & connection_mode, &
            & connection_width, &
            & connection_distance, &
            & connection_manning_n, &
            & connection_sill_elevation
        character(*), intent(in) :: directory
        character(*), intent(in) :: date_text
        real(real64), allocatable, intent(in) :: face_q(:)
        integer :: output_unit
        integer :: status
        integer :: i_face

        if (connection_count == 0) return
        if (.not. allocated(face_q)) error stop 'Connection restart state is not allocated'
        if (size(face_q) /= connection_count) error stop 'Connection restart state size mismatch'
        if (.not. all(ieee_is_finite(face_q))) error stop 'Nonfinite connection restart discharge'
        open (newunit=output_unit, file=directory//'connection_state_'//trim(date_text)//'.txt', &
            & status='replace', action='write', iostat=status)
        if (status /= 0) error stop 'Cannot write lateral connection restart companion'
        write (output_unit, '(a)') state_version
        write (output_unit, '(a)') '# '//state_header
        do i_face = 1, connection_count
            write (output_unit, '(a,3(1x,i0),5(1x,es25.17e3))', iostat=status) &
                & trim(connection_id(i_face)), connection_from_catchment(i_face), connection_to_catchment(i_face), &
                & connection_mode(i_face), connection_width(i_face), connection_distance(i_face), &
                & connection_manning_n(i_face), connection_sill_elevation(i_face), face_q(i_face)
            if (status /= 0) error stop 'Cannot write lateral connection restart record'
        end do
        close (output_unit, iostat=status)
        if (status /= 0) error stop 'Cannot close lateral connection restart companion'
    end subroutine write_connection_state

    subroutine read_connection_state_line( &
        & input_unit, &
        & line, &
        & found)
        integer, intent(in) :: input_unit
        character(*), intent(out) :: line
        logical, intent(out) :: found
        integer :: status

        found = .false.
        do
            ! A complete physical record must fit; advancing reads would hide trailing fields.
            read (input_unit, '(a)', advance='no', iostat=status) line
            if (status == iostat_end) return
            if (status /= iostat_eor) error stop 'Invalid or overlong connection restart record'
            line = adjustl(line)
            if (len_trim(line) == 0) cycle
            if (line(1:1) == '#') cycle
            found = .true.
            return
        end do
    end subroutine read_connection_state_line

    pure integer function find_connection( &
        & id_text) result(connection_index)
        use parameters, only: &
            & connection_count, &
            & connection_id
        character(*), intent(in) :: id_text
        integer :: i_face

        connection_index = 0
        do i_face = 1, connection_count
            if (connection_id(i_face) /= id_text) cycle
            connection_index = i_face
            return
        end do
    end function find_connection

end module hotstart_io
