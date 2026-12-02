module hotstart_io

    use, intrinsic :: iso_fortran_env, only: int32, int64, real32, real64, file_storage_size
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
                hydraulics%face_q(i_catch) = inertial_state_vector(state_index)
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
                inertial_state_vector(state_index) = hydraulics%face_q(i_catch)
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
    end subroutine write_hotstart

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
