module hotstart_io

    use, intrinsic :: iso_fortran_env, only: int32, int64, real32, real64, iostat_eor, file_storage_size
    use series_io, only: count_tokens
    use connection_io, only: &
        & read_connection_state, &
        & write_connection_state
    use, intrinsic :: ieee_arithmetic, only: ieee_is_finite
    use geometry_types, only: &
        & catchment_geometry, &
        & river_geometry
    use river_types, only: &
        & river_parameters, &
        & river_state, &
        & land_river_exchange
    implicit none
    private
    public :: read_hotstart, read_hotstart_schedule, write_hotstart

contains

    subroutine read_hotstart_schedule( &
        & settings, &
        & io)

        use configuration_types, only: &
            & run_settings, &
            & io_settings
        use file_units, only: &
            & io_unit_hotstart_list

        implicit none

        type(run_settings), intent(in) :: settings
        type(io_settings), intent(inout) :: io

        integer(int32) :: i_step

        associate ( &
            & in_dir => io%input_directory, &
            & hot_dates => io%hotstart_write_schedule, &
            & n_steps => settings%timestep_count)    ! timestep count [1]

            open (io_unit_hotstart_list, file=in_dir//'hotstart_schedule.txt', status='OLD', action='READ')
            hot_dates = 0
            do i_step = 1, n_steps
                read (io_unit_hotstart_list, *) hot_dates(i_step)
            end do
            close (io_unit_hotstart_list)
        end associate
    end subroutine read_hotstart_schedule

    subroutine read_hotstart( &
        & clock, &
        & io, &
        & basin, &
        & channels, &
        & weather, &
        & soil_storage, &
        & canopy, &
        & stores, &
        & river_coefficients, &
        & exchange, &
        & hydraulics)

        use configuration_types, only: &
            & simulation_clock, &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use meteorology_types, only: &
            & atmospheric_forcing
        use land_types, only: &
            & soil_state, &
            & canopy_state, &
            & catchment_state
        use river_types, only: &
            & river_parameters, &
            & land_river_exchange, &
            & river_state
        use file_units, only: &
            & io_unit_inertial_hotstart, &
            & io_unit_water_balance_hotstart

        implicit none

        type(simulation_clock), intent(in) :: clock
        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(atmospheric_forcing), intent(inout) :: weather
        type(soil_state), intent(inout) :: soil_storage
        type(canopy_state), intent(inout) :: canopy
        type(catchment_state), intent(inout) :: stores
        type(river_parameters), intent(in) :: river_coefficients
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics

        integer(int32) :: i_catch
        integer(int32) :: i_hru
        integer(int32) :: record_length
        integer(int32) :: state_index
        integer(int32) :: state_variable_count
        integer(int32) :: reach_index
        integer(int64) :: file_size
        integer :: read_status
        real(real32), allocatable :: hotstart_water_balance_vector(:)
        real(real64), allocatable :: inertial_state_vector(:)
        character(len=10) :: hotstart_filename
        logical :: file_exists

        real(real64) :: reserved_face_q(basin%catchment_count)

        reserved_face_q = 0
        associate ( &
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & n_hru => basin%hru_count, &            ! hru count [1]
            & n_musk => river_coefficients%muskingum_reach_count, &    ! muskingum reach count [1]
            & year => clock%year, &
            & month => clock%month, &
            & day => clock%day, &
            & hour => clock%hour, &
            & hot_dir => io%hotstart_input_directory, &
            & w_soil => soil_storage%soil_water_storage, &    ! soil water storage [mm]
            & v_bas => stores%groundwater_storage, &    ! groundwater storage [m3]
            & v_int => stores%subsurface_storage, &     ! subsurface storage [m3]
            & v_sup => stores%surface_storage, &        ! surface storage [m3]
            & t_air => weather%air_temperature, &    ! air temperature [deg C]
            & q_in => hydraulics%incoming_q_current, &               ! incoming discharge current [m3/s]
            & q_out => hydraulics%outgoing_q_current, &              ! outgoing discharge current [m3/s]
            & q_init => hydraulics%initial_river_q, &                ! initial river discharge [m3/s]
            & q_river => hydraulics%inertial_q, &                    ! inertial discharge [m3/s]
            & h_river => hydraulics%water_depth, &                   ! water depth [m]
            & z_surface => hydraulics%water_surface_elevation, &     ! water surface elevation [m]
            & v_river_prev => hydraulics%previous_water_volume, &    ! previous water volume [m3]
            & v_river => hydraulics%current_water_volume, &          ! current water volume [m3]
            & a_flood => hydraulics%current_flooded_area, &          ! current flooded area [km2]
            & i_stage => hydraulics%stage_table_index, &
            & q_neighbor => hydraulics%neighbor_q, &                 ! neighbor discharge [m3/s]
            & si => canopy%interception_storage, &    ! interception storage [mm]
            & q_lat => exchange%catchment_q_current)    ! catchment discharge current [m3/s]

            state_variable_count = n_catch*n_hru
            state_variable_count = state_variable_count + 6*n_catch
            state_variable_count = state_variable_count + n_catch*n_hru
            state_variable_count = state_variable_count + sum(n_musk) + n_catch
            state_variable_count = state_variable_count + n_catch
            !
            allocate (hotstart_water_balance_vector(state_variable_count))
            inquire (iolength=record_length) hotstart_water_balance_vector

            !Set the current datestring to read file (skipping minute)
            hotstart_filename = format_date_string(year, month, day, hour)

            !Check if the hotstart exists
            inquire (file=hot_dir//'runoff_state_'//trim(hotstart_filename)//'.bin', exist=file_exists)
            if (.not. file_exists) then
                write (*, *) 'A problem occurred when reading runoff_state_'// &
                    & trim(hotstart_filename)//'.bin. File does not exist, simulation aborted.'
                error stop 'Missing water balance hotstart file'
            end if

            write (*, *)
            write (*, *) 'Reading Water Balance State Variables for: ', hotstart_filename

            inquire (file=hot_dir//'runoff_state_'//trim(hotstart_filename)//'.bin', size=file_size)
            if (file_size /= int(size(hotstart_water_balance_vector), int64) &
                & *storage_size(hotstart_water_balance_vector, kind=int64)/int(file_storage_size, int64)) &
                & error stop 'Invalid runoff_state hotstart file size'
            open (io_unit_water_balance_hotstart, file=hot_dir//'runoff_state_'//trim(hotstart_filename)//'.bin', &
                & status='old', recl=record_length, form='UNFORMATTED', access='DIRECT', iostat=read_status)
            if (read_status /= 0) error stop 'Cannot open runoff_state hotstart file'

            read (io_unit_water_balance_hotstart, rec=1, iostat=read_status) hotstart_water_balance_vector
            if (read_status /= 0) error stop 'Cannot read runoff_state hotstart file'
            if (.not. all(ieee_is_finite(hotstart_water_balance_vector))) error stop 'Nonfinite runoff_state hotstart payload'
            ! Reading state variables:

            state_index = 0
            do i_catch = 1, n_catch
                do i_hru = 1, n_hru
                    state_index = state_index + 1
                    w_soil(i_catch, i_hru) = real(hotstart_water_balance_vector(state_index), real64)
                    !Reading Soil Moisture
                end do
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                v_bas(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
                !Reading water in baseflow reservoir
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                v_int(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
                !Reading water in subsurface reservoir
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                v_sup(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
                !Reading water surface volume
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                t_air(i_catch) = hotstart_water_balance_vector(state_index)
                !Reading Temperature
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                q_in(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
                !Reading Flow entering into the catchment
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                q_out(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
                !Reading Flow going out of catchment
            end do
            do i_catch = 1, n_catch
                do i_hru = 1, n_hru
                    state_index = state_index + 1
                    si(i_catch, i_hru) = real(hotstart_water_balance_vector(state_index), real64)
                    !Reading Canopy interception volume
                end do
            end do
            do i_catch = 1, n_catch
                do reach_index = 1, n_musk(i_catch) + 1
                    state_index = state_index + 1
                    q_init(i_catch, reach_index) = real(hotstart_water_balance_vector(state_index), real64)
                    !Reading Canopy interception volume
                end do
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                q_lat(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
                !Reading Runoff generation at each cell
            end do

            close (io_unit_water_balance_hotstart)
            deallocate (hotstart_water_balance_vector)

            state_variable_count = (9*n_catch)
            ! Variables from inertial routing
            allocate (inertial_state_vector(state_variable_count))
            inquire (iolength=record_length) inertial_state_vector

            write (*, *) 'Reading Hydraulic State Variables for: ', hotstart_filename
            write (*, *)

            inquire (file=hot_dir//'inertial_state_'//trim(hotstart_filename)//'.bin', exist=file_exists, size=file_size)
            if (.not. file_exists) error stop 'Missing inertial_state hotstart file'
            ! IOLENGTH uses compiler record units; SIZE uses file storage units on both GNU and Intel.
            if (file_size /= int(size(inertial_state_vector), int64) &
                & *storage_size(inertial_state_vector, kind=int64)/int(file_storage_size, int64)) &
                & error stop 'Invalid inertial_state hotstart file size'
            open (io_unit_inertial_hotstart, file=hot_dir//'inertial_state_'//trim(hotstart_filename)//'.bin', &
                & status='old', recl=record_length, form='UNFORMATTED', access='DIRECT', iostat=read_status)
            if (read_status /= 0) error stop 'Cannot open inertial_state hotstart file'
            read (io_unit_inertial_hotstart, rec=1, iostat=read_status) inertial_state_vector
            if (read_status /= 0) error stop 'Cannot read inertial_state hotstart file'
            if (.not. all(ieee_is_finite(inertial_state_vector))) error stop 'Nonfinite inertial_state hotstart payload'
            ! Reading state variables:

            state_index = 0
            do i_catch = 1, n_catch
                state_index = state_index + 1
                q_river(i_catch) = inertial_state_vector(state_index)
                !Streamflow at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                h_river(i_catch) = inertial_state_vector(state_index)
                !Water depth at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                z_surface(i_catch) = inertial_state_vector(state_index)
                !Water elevation at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                v_river_prev(i_catch) = inertial_state_vector(state_index)
                !Previous Water storage at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                v_river(i_catch) = inertial_state_vector(state_index)
                !Actual Water storage at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                a_flood(i_catch) = inertial_state_vector(state_index)
                !Flooded Area at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                i_stage(i_catch) = int(inertial_state_vector(state_index))
                !Index of Volume level at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                reserved_face_q(i_catch) = inertial_state_vector(state_index)
                !Streamflow coming (or leaving) the catchment through connections
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                q_neighbor(i_catch) = inertial_state_vector(state_index)
                !Updated flow for interconnections (signal can be positive or negative)
            end do

            deallocate (inertial_state_vector)
            close (io_unit_inertial_hotstart)
        end associate
        call read_mc_state( &
            & io%hotstart_input_directory, &
            & hotstart_filename, &
            & basin, &
            & channels, &
            & river_coefficients, &
            & exchange, &
            & hydraulics)
        call read_connection_state( &
            & io%hotstart_input_directory, &
            & hotstart_filename, &
            & river_coefficients%connections, &
            & hydraulics%connections)
    end subroutine read_hotstart

    subroutine write_hotstart( &
        & clock, &
        & io, &
        & basin, &
        & channels, &
        & weather, &
        & soil_storage, &
        & canopy, &
        & stores, &
        & river_coefficients, &
        & exchange, &
        & hydraulics)
        use date_time, only: &
            & convert_julian_day_to_calendar

        use configuration_types, only: &
            & simulation_clock, &
            & io_settings
        use geometry_types, only: &
            & catchment_geometry, &
            & river_geometry
        use meteorology_types, only: &
            & atmospheric_forcing
        use land_types, only: &
            & soil_state, &
            & canopy_state, &
            & catchment_state
        use river_types, only: &
            & river_parameters, &
            & land_river_exchange, &
            & river_state
        use file_units, only: &
            & io_unit_inertial_hotstart, &
            & io_unit_water_balance_hotstart

        implicit none

        type(simulation_clock), intent(inout) :: clock
        type(io_settings), intent(in) :: io
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(atmospheric_forcing), intent(in) :: weather
        type(soil_state), intent(in) :: soil_storage
        type(canopy_state), intent(in) :: canopy
        type(catchment_state), intent(in) :: stores
        type(river_parameters), intent(in) :: river_coefficients
        type(land_river_exchange), intent(in) :: exchange
        type(river_state), intent(in) :: hydraulics

        integer(int32) :: i_catch
        integer(int32) :: i_hru
        integer(int32) :: record_length
        integer(int32) :: state_index
        integer(int32) :: state_variable_count
        integer(int32) :: reach_index
        real(real32), allocatable :: hotstart_water_balance_vector(:)
        real(real64), allocatable :: inertial_state_vector(:)
        character(len=10) :: hotstart_filename

        real(real64) :: reserved_face_q(basin%catchment_count)

        reserved_face_q = 0
        associate ( &
            & n_catch => basin%catchment_count, &    ! catchment count [1]
            & n_hru => basin%hru_count, &            ! hru count [1]
            & n_musk => river_coefficients%muskingum_reach_count, &    ! muskingum reach count [1]
            & hot_write => io%hotstart_write_mode, &
            & hot_dir => io%hotstart_input_directory, &
            & jday => clock%julian_day, &
            & year => clock%year, &
            & month => clock%month, &
            & day => clock%day, &
            & hour => clock%hour, &
            & minute => clock%minute, &
            & w_soil => soil_storage%soil_water_storage, &    ! soil water storage [mm]
            & v_bas => stores%groundwater_storage, &    ! groundwater storage [m3]
            & v_int => stores%subsurface_storage, &     ! subsurface storage [m3]
            & v_sup => stores%surface_storage, &        ! surface storage [m3]
            & t_air => weather%air_temperature, &    ! air temperature [deg C]
            & q_in => hydraulics%incoming_q_current, &               ! incoming discharge current [m3/s]
            & q_out => hydraulics%outgoing_q_current, &              ! outgoing discharge current [m3/s]
            & q_init => hydraulics%initial_river_q, &                ! initial river discharge [m3/s]
            & q_river => hydraulics%inertial_q, &                    ! inertial discharge [m3/s]
            & h_river => hydraulics%water_depth, &                   ! water depth [m]
            & z_surface => hydraulics%water_surface_elevation, &     ! water surface elevation [m]
            & v_river_prev => hydraulics%previous_water_volume, &    ! previous water volume [m3]
            & v_river => hydraulics%current_water_volume, &          ! current water volume [m3]
            & a_flood => hydraulics%current_flooded_area, &          ! current flooded area [km2]
            & i_stage => hydraulics%stage_table_index, &
            & q_neighbor => hydraulics%neighbor_q, &                 ! neighbor discharge [m3/s]
            & si => canopy%interception_storage, &    ! interception storage [mm]
            & q_lat => exchange%catchment_q_current)    ! catchment discharge current [m3/s]

            state_variable_count = n_catch*n_hru
            state_variable_count = state_variable_count + 6*n_catch
            state_variable_count = state_variable_count + n_catch*n_hru
            state_variable_count = state_variable_count + sum(n_musk) + n_catch
            state_variable_count = state_variable_count + n_catch
            !

            ! For option 1, model state variables are saved only at the end of simulation
            ! (state_index.e. They will allow starting the MGB one timestep after the end date)
            if (hot_write == 1) then

                ! compute calendar date
                call convert_julian_day_to_calendar( &
                    & jday, &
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

            open (io_unit_water_balance_hotstart, file=hot_dir//'runoff_state_'//trim(hotstart_filename)//'.bin', &
                & status='replace', recl=record_length, form='UNFORMATTED', access='DIRECT')

            write (*, *) 'Writing Water Balance State Variables for: ', hotstart_filename

            ! Writing state variables:
            state_index = 0
            do i_catch = 1, n_catch
                do i_hru = 1, n_hru
                    state_index = state_index + 1
                    hotstart_water_balance_vector(state_index) = real(w_soil(i_catch, i_hru), real32)
                    !Soil Water for each HRU
                end do
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                hotstart_water_balance_vector(state_index) = real(v_bas(i_catch), real32)
                !Reservoir Volume for baseflow
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                hotstart_water_balance_vector(state_index) = real(v_int(i_catch), real32)
                !Reservoir Volume for subsurface flow
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                hotstart_water_balance_vector(state_index) = real(v_sup(i_catch), real32)
                !Reservoir Volume for surface flow
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                hotstart_water_balance_vector(state_index) = t_air(i_catch)
                !Temperature in previous time step
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                hotstart_water_balance_vector(state_index) = real(q_in(i_catch), real32)
                !Streamflow at upstream of catchments
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                hotstart_water_balance_vector(state_index) = real(q_out(i_catch), real32)
                !Streamflow at downstream of catchments
            end do
            do i_catch = 1, n_catch
                do i_hru = 1, n_hru
                    state_index = state_index + 1
                    hotstart_water_balance_vector(state_index) = real(si(i_catch, i_hru), real32)
                    !Intercepted water stored on canopy reservoir
                end do
            end do
            do i_catch = 1, n_catch
                do reach_index = 1, n_musk(i_catch) + 1
                    state_index = state_index + 1
                    hotstart_water_balance_vector(state_index) = real(q_init(i_catch, reach_index), real32)
                end do
            end do
            do i_catch = 1, n_catch
                state_index = state_index + 1
                hotstart_water_balance_vector(state_index) = real(q_lat(i_catch), real32)
                !Runoff generated at catchment
            end do

            write (io_unit_water_balance_hotstart, rec=1) &
                & (hotstart_water_balance_vector(state_index), state_index=1, state_variable_count)
            deallocate (hotstart_water_balance_vector)

            close (io_unit_water_balance_hotstart)

            state_variable_count = (9*n_catch)
            ! Variables from inertial routing

            write (*, *) 'Writing Hydraulic State Variables for: ', hotstart_filename
            ! Values below are stored as real64.

            allocate (inertial_state_vector(state_variable_count))
            inquire (iolength=record_length) inertial_state_vector

            open (io_unit_inertial_hotstart, file=hot_dir//'inertial_state_'//trim(hotstart_filename)//'.bin', &
                & status='replace', recl=record_length, form='UNFORMATTED', access='DIRECT')

            state_index = 0
            do i_catch = 1, n_catch
                state_index = state_index + 1
                inertial_state_vector(state_index) = q_river(i_catch)
                !Streamflow at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                inertial_state_vector(state_index) = 0
                if (river_coefficients%routing_method(i_catch) == 1) &
                    & inertial_state_vector(state_index) = h_river(i_catch)
                !Water depth at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                inertial_state_vector(state_index) = 0
                if (river_coefficients%routing_method(i_catch) == 1) &
                    & inertial_state_vector(state_index) = z_surface(i_catch)
                !Water elevation at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                inertial_state_vector(state_index) = 0
                if (river_coefficients%routing_method(i_catch) == 1) &
                    & inertial_state_vector(state_index) = v_river_prev(i_catch)
                !Previous Water storage at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                inertial_state_vector(state_index) = 0
                if (river_coefficients%routing_method(i_catch) == 1) &
                    & inertial_state_vector(state_index) = v_river(i_catch)
                !Actual Water storage at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                inertial_state_vector(state_index) = 0
                if (river_coefficients%routing_method(i_catch) == 1) &
                    & inertial_state_vector(state_index) = a_flood(i_catch)
                !Flooded Area at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                inertial_state_vector(state_index) = 0
                if (river_coefficients%routing_method(i_catch) == 1) &
                    & inertial_state_vector(state_index) = real(i_stage(i_catch), real64)
                !index of Volume level at catchment (i_catch)
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                inertial_state_vector(state_index) = reserved_face_q(i_catch)
                !Streamflow coming (or leaving) the catchment through connections
            end do

            do i_catch = 1, n_catch
                state_index = state_index + 1
                inertial_state_vector(state_index) = 0
                if (river_coefficients%routing_method(i_catch) == 1) &
                    & inertial_state_vector(state_index) = q_neighbor(i_catch)
                !Updated flow for interconnections (signal can be positive or negative)
            end do

            write (io_unit_inertial_hotstart, rec=1) (inertial_state_vector(state_index), state_index=1, state_variable_count)

            deallocate (inertial_state_vector)
            close (io_unit_inertial_hotstart)
        end associate
        call write_mc_state( &
            & io%hotstart_input_directory, &
            & hotstart_filename, &
            & basin, &
            & channels, &
            & river_coefficients, &
            & exchange, &
            & hydraulics)
        call write_connection_state( &
            & io%hotstart_input_directory, &
            & hotstart_filename, &
            & river_coefficients%connections, &
            & hydraulics%connections)
    end subroutine write_hotstart

    function mc_configuration( &
        & channels, &
        & coefficients, &
        & catchment) result(values)
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(in) :: coefficients
        integer, intent(in) :: catchment
        real(real64) :: values(7)
        values = [real(real64) :: coefficients%muskingum_timestep(catchment), coefficients%wave_celerity(catchment), &
            & coefficients%reference_q(catchment), channels%river_length(catchment), channels%river_width(catchment), &
            & channels%river_slope(catchment), channels%n_manning(catchment)]
    end function mc_configuration

    subroutine write_mc_state( &
        & directory, &
        & date_text, &
        & basin, &
        & channels, &
        & coefficients, &
        & exchange, &
        & hydraulics)
        character(*), intent(in) :: directory
        character(*), intent(in) :: date_text
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(in) :: coefficients
        type(land_river_exchange), intent(in) :: exchange
        type(river_state), intent(in) :: hydraulics
        integer :: unit
        integer :: catchment
        integer :: reaches
        if (.not. any(coefficients%routing_method == 0)) return
        open(newunit=unit,file=trim(directory)//'muskingum_state_'//date_text//'.txt',status='replace',action='write')
        write(unit,'(a)') 'MGB_MC_STATE_V1'
        write(unit,'(i0)') basin%catchment_count
        do catchment = 1,basin%catchment_count
            reaches = coefficients%muskingum_reach_count(catchment)
            write(unit,'(4(i0,1x))') catchment,basin%downstream_catchment(catchment),reaches, &
                & coefficients%routing_method(catchment)
            write(unit,'(*(es26.17e3,1x))') mc_configuration(channels,coefficients,catchment)
            write(unit,'(*(es26.17e3,1x))') hydraulics%groundwater_routing_volume(catchment), &
                & hydraulics%subsurface_routing_volume(catchment),hydraulics%surface_routing_volume(catchment), &
                & hydraulics%incoming_q_current(catchment),hydraulics%outgoing_q_current(catchment), &
                & exchange%catchment_q_current(catchment)
            write(unit,'(*(es26.17e3,1x))') hydraulics%initial_river_q(catchment,1:reaches+1)
        end do
        close(unit)
    end subroutine write_mc_state

    subroutine read_mc_record( &
        & unit, &
        & expected, &
        & line)
        integer, intent(in) :: unit
        integer, intent(in) :: expected
        character(*), intent(out) :: line
        integer :: status
        read(unit,'(a)',advance='no',iostat=status) line
        if (status == 0) error stop 'Overlong Muskingum-Cunge restart numeric record'
        if (status /= iostat_eor) error stop 'Missing Muskingum-Cunge restart numeric record'
        if (count_tokens(line) /= expected .or. scan(line,',/*'//achar(39)//achar(34)) /= 0) &
            & error stop 'Malformed Muskingum-Cunge restart numeric record'
    end subroutine read_mc_record

    subroutine read_mc_state( &
        & directory, &
        & date_text, &
        & basin, &
        & channels, &
        & coefficients, &
        & exchange, &
        & hydraulics)
        character(*), intent(in) :: directory
        character(*), intent(in) :: date_text
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(river_parameters), intent(in) :: coefficients
        type(land_river_exchange), intent(inout) :: exchange
        type(river_state), intent(inout) :: hydraulics
        integer :: unit
        integer :: status
        integer :: catchment
        integer :: count
        integer :: saved_catchment
        integer :: downstream
        integer :: reaches
        integer :: method
        character(128) :: header
        character(16384) :: line
        real(real64) :: configuration(7)
        real(real64) :: values(6)
        if (.not. any(coefficients%routing_method == 0)) return
        open(newunit=unit,file=trim(directory)//'muskingum_state_'//date_text//'.txt', status='old',action='read',iostat=status)
        if (status /= 0) error stop 'Missing required Muskingum-Cunge restart companion'
        read(unit,'(a)',iostat=status) header
        if (status /= 0 .or. trim(header) /= 'MGB_MC_STATE_V1') error stop 'Invalid Muskingum-Cunge restart header'
        call read_mc_record( &
            & unit, &
            & 1, &
            & line)
        read(line,*,iostat=status) count
        if (status /= 0 .or. count /= basin%catchment_count) error stop 'Muskingum-Cunge restart catchment count mismatch'
        do catchment = 1,count
            call read_mc_record( &
                & unit, &
                & 4, &
                & line)
            read(line,*,iostat=status) saved_catchment,downstream,reaches,method
            if (status /= 0) error stop 'Malformed Muskingum-Cunge restart topology'
            if (saved_catchment /= catchment .or. downstream /= basin%downstream_catchment(catchment) .or. &
                & reaches /= coefficients%muskingum_reach_count(catchment) .or. &
                & method /= coefficients%routing_method(catchment)) error stop 'Muskingum-Cunge restart topology mismatch'
            call read_mc_record( &
                & unit, &
                & 7, &
                & line)
            read(line,*,iostat=status) configuration
            if (status /= 0) error stop 'Malformed Muskingum-Cunge restart configuration'
            if (.not. all(ieee_is_finite(configuration))) error stop 'Nonfinite Muskingum-Cunge restart configuration'
            if (any(configuration /= mc_configuration(channels,coefficients,catchment))) &
                & error stop 'Muskingum-Cunge restart routing configuration mismatch'
            call read_mc_record( &
                & unit, &
                & 6, &
                & line)
            read(line,*,iostat=status) values
            if (status /= 0) error stop 'Malformed Muskingum-Cunge restart water state'
            if (.not. all(ieee_is_finite(values))) error stop 'Nonfinite Muskingum-Cunge restart water state'
            if (any(values < 0)) error stop 'Invalid Muskingum-Cunge restart water state'
            call read_mc_record( &
                & unit, &
                & reaches+1, &
                & line)
            read(line,*,iostat=status) hydraulics%initial_river_q(catchment,1:reaches+1)
            if (status /= 0) error stop 'Malformed Muskingum-Cunge restart reach state'
            if (.not. all(ieee_is_finite(hydraulics%initial_river_q(catchment,1:reaches+1)))) &
                & error stop 'Nonfinite Muskingum-Cunge restart reach state'
            if (any(hydraulics%initial_river_q(catchment,1:reaches+1) < 0)) &
                & error stop 'Invalid Muskingum-Cunge restart reach state'
            hydraulics%groundwater_routing_volume(catchment) = values(1)
            hydraulics%subsurface_routing_volume(catchment) = values(2)
            hydraulics%surface_routing_volume(catchment) = values(3)
            hydraulics%incoming_q_current(catchment) = values(4)
            hydraulics%outgoing_q_current(catchment) = values(5)
            hydraulics%incoming_q_previous(catchment) = values(4)
            hydraulics%outgoing_q_previous(catchment) = values(5)
            hydraulics%inertial_q(catchment) = values(5)
            exchange%catchment_q_current(catchment) = values(6)
            exchange%catchment_q_previous(catchment) = values(6)
        end do
        do
            read(unit,'(a)',iostat=status) header
            if (status /= 0) exit
            if (len_trim(header) > 0) error stop 'Unexpected Muskingum-Cunge restart trailing record'
        end do
        close(unit)
    end subroutine read_mc_state

    function format_date_string( &
        & year, &
        & month, &
        & day, &
        & hour) result(date_text)
        implicit none

        integer(int32), intent(in) :: year
        integer(int32), intent(in) :: month
        integer(int32), intent(in) :: day
        integer(int32), intent(in) :: hour
        character(10) :: date_text

        write (date_text, "(I4,I2.2,I2.2,I2.2)") year, month, day, hour

    end function format_date_string

end module hotstart_io
