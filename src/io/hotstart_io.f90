module hotstart_io

    use, intrinsic :: iso_fortran_env, only: int32, real32, real64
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

        open (io_unit_hotstart_list, file=io%input_directory//'hotstart_schedule.txt', status='OLD', action='READ')
        io%hotstart_write_schedule = 0
        do i_step = 1, settings%timestep_count
            read (io_unit_hotstart_list, *) io%hotstart_write_schedule(i_step)
        end do
        close (io_unit_hotstart_list)
    end subroutine read_hotstart_schedule

    subroutine read_hotstart( &
        & clock, &
        & io, &
        & basin, &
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
            & catchment_geometry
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
        real(real32), allocatable :: hotstart_water_balance_vector(:)
        real(real64), allocatable :: inertial_state_vector(:)
        character(len=10) :: hotstart_filename
        logical :: file_exists

        state_variable_count = basin%catchment_count*basin%hru_count
        state_variable_count = state_variable_count + 6*basin%catchment_count
        state_variable_count = state_variable_count + basin%catchment_count*basin%hru_count
        state_variable_count = state_variable_count + sum(river_coefficients%muskingum_reach_count) + basin%catchment_count
        state_variable_count = state_variable_count + basin%catchment_count
        !
        allocate (hotstart_water_balance_vector(state_variable_count))
        inquire (iolength=record_length) hotstart_water_balance_vector

        !Set the current datestring to read file (skipping minute)
        hotstart_filename = format_date_string(clock%year, clock%month, clock%day, clock%hour)

        !Check if the hotstart exists
        inquire (file=io%hotstart_input_directory//'runoff_state_'//trim(hotstart_filename)//'.bin', exist=file_exists)
        if (.not. file_exists) then
            write (*, *) 'A problem occurred when reading runoff_state_'// &
                & trim(hotstart_filename)//'.bin. File does not exist, simulation aborted.'
            error stop 'Missing water balance hotstart file'
        end if

        write (*, *)
        write (*, *) 'Reading Water Balance State Variables for: ', hotstart_filename

        open (io_unit_water_balance_hotstart, file=io%hotstart_input_directory//'runoff_state_'//trim(hotstart_filename)//'.bin', &
            & status='old', recl=record_length, form='UNFORMATTED', access='DIRECT')

        read (io_unit_water_balance_hotstart, rec=1) (hotstart_water_balance_vector(state_index), &
            & state_index=1, state_variable_count)
        ! Reading state variables:

        state_index = 0
        do i_catch = 1, basin%catchment_count
            do i_hru = 1, basin%hru_count
                state_index = state_index + 1
                soil_storage%soil_water_storage(i_catch, i_hru) = real(hotstart_water_balance_vector(state_index), real64)
                !Reading Soil Moisture
            end do
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            stores%groundwater_storage(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
            !Reading water in baseflow reservoir
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            stores%subsurface_storage(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
            !Reading water in subsurface reservoir
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            stores%surface_storage(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
            !Reading water surface volume
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            weather%air_temperature(i_catch) = hotstart_water_balance_vector(state_index)
            !Reading Temperature
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hydraulics%incoming_q_current(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
            !Reading Flow entering into the catchment
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hydraulics%outgoing_q_current(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
            !Reading Flow going out of catchment
        end do
        do i_catch = 1, basin%catchment_count
            do i_hru = 1, basin%hru_count
                state_index = state_index + 1
                canopy%interception_storage(i_catch, i_hru) = real(hotstart_water_balance_vector(state_index), real64)
                !Reading Canopy interception volume
            end do
        end do
        do i_catch = 1, basin%catchment_count
            do reach_index = 1, river_coefficients%muskingum_reach_count(i_catch) + 1
                state_index = state_index + 1
                hydraulics%initial_river_q(i_catch, reach_index) = real(hotstart_water_balance_vector(state_index), real64)
                !Reading Canopy interception volume
            end do
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            exchange%catchment_q_current(i_catch) = real(hotstart_water_balance_vector(state_index), real64)
            !Reading Runoff generation at each cell
        end do

        close (io_unit_water_balance_hotstart)
        deallocate (hotstart_water_balance_vector)

        state_variable_count = (9*basin%catchment_count)
        ! Variables from inertial routing
        allocate (inertial_state_vector(state_variable_count))
        inquire (iolength=record_length) inertial_state_vector

        write (*, *) 'Reading Hydraulic State Variables for: ', hotstart_filename
        write (*, *)

        open (io_unit_inertial_hotstart, file=io%hotstart_input_directory//'inertial_state_'//trim(hotstart_filename)//'.bin', &
            & status='old', recl=record_length, form='UNFORMATTED', access='DIRECT')
        read (io_unit_inertial_hotstart, rec=1) (inertial_state_vector(state_index), state_index=1, state_variable_count)
        ! Reading state variables:

        state_index = 0
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hydraulics%inertial_q(i_catch) = inertial_state_vector(state_index)
            !Streamflow at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hydraulics%water_depth(i_catch) = inertial_state_vector(state_index)
            !Water depth at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hydraulics%water_surface_elevation(i_catch) = inertial_state_vector(state_index)
            !Water elevation at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hydraulics%previous_water_volume(i_catch) = inertial_state_vector(state_index)
            !Previous Water storage at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hydraulics%current_water_volume(i_catch) = inertial_state_vector(state_index)
            !Actual Water storage at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hydraulics%current_flooded_area(i_catch) = inertial_state_vector(state_index)
            !Flooded Area at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hydraulics%stage_table_index(i_catch) = int(inertial_state_vector(state_index))
            !Index of Volume level at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hydraulics%face_q(i_catch) = inertial_state_vector(state_index)
            !Streamflow coming (or leaving) the catchment through connections
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hydraulics%neighbor_q(i_catch) = inertial_state_vector(state_index)
            !Updated flow for interconnections (signal can be positive or negative)
        end do

        deallocate (inertial_state_vector)
        close (io_unit_inertial_hotstart)

        return
    end

    subroutine write_hotstart( &
        & clock, &
        & io, &
        & basin, &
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
            & catchment_geometry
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

        state_variable_count = basin%catchment_count*basin%hru_count
        state_variable_count = state_variable_count + 6*basin%catchment_count
        state_variable_count = state_variable_count + basin%catchment_count*basin%hru_count
        state_variable_count = state_variable_count + sum(river_coefficients%muskingum_reach_count) + basin%catchment_count
        state_variable_count = state_variable_count + basin%catchment_count
        !

        ! For option 1, model state variables are saved only at the end of simulation
        ! (state_index.e. They will allow starting the MGB one timestep after the end date)
        if (io%hotstart_write_mode == 1) then

            ! compute calendar date
            call convert_julian_day_to_calendar( &
                & clock%julian_day, &
                & clock%year, &
                & clock%month, &
                & clock%day, &
                & clock%hour, &
                & clock%minute)

            ! For option 2, check if the current timestep is flagged to save MGB initial
            ! conditions for the beginning of each time step.
            ! For option 3, model state variables will be saved for the beginning of each time
            ! step,
            ! and also for the end of simulation. hotstart_write_mode will be automatically set to
            ! 1
            ! at the end of simulation
        end if

        !Set the current datestring to save file (skipping minute)
        hotstart_filename = format_date_string(clock%year, clock%month, clock%day, clock%hour)

        allocate (hotstart_water_balance_vector(state_variable_count))
        inquire (iolength=record_length) hotstart_water_balance_vector

        open (io_unit_water_balance_hotstart, file=io%hotstart_input_directory//'runoff_state_'//trim(hotstart_filename)//'.bin', &
            & status='unknown', recl=record_length, form='UNFORMATTED', access='DIRECT')

        write (*, *) 'Writing Water Balance State Variables for: ', hotstart_filename

        ! Writing state variables:
        state_index = 0
        do i_catch = 1, basin%catchment_count
            do i_hru = 1, basin%hru_count
                state_index = state_index + 1
                hotstart_water_balance_vector(state_index) = real(soil_storage%soil_water_storage(i_catch, i_hru), real32)
                !Soil Water for each HRU
            end do
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = real(stores%groundwater_storage(i_catch), real32)
            !Reservoir Volume for baseflow
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = real(stores%subsurface_storage(i_catch), real32)
            !Reservoir Volume for subsurface flow
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = real(stores%surface_storage(i_catch), real32)
            !Reservoir Volume for surface flow
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = weather%air_temperature(i_catch)
            !Temperature in previous time step
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = real(hydraulics%incoming_q_current(i_catch), real32)
            !Streamflow at upstream of catchments
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = real(hydraulics%outgoing_q_current(i_catch), real32)
            !Streamflow at downstream of catchments
        end do
        do i_catch = 1, basin%catchment_count
            do i_hru = 1, basin%hru_count
                state_index = state_index + 1
                hotstart_water_balance_vector(state_index) = real(canopy%interception_storage(i_catch, i_hru), real32)
                !Intercepted water stored on canopy reservoir
            end do
        end do
        do i_catch = 1, basin%catchment_count
            do reach_index = 1, river_coefficients%muskingum_reach_count(i_catch) + 1
                state_index = state_index + 1
                hotstart_water_balance_vector(state_index) = real(hydraulics%initial_river_q(i_catch, reach_index), real32)
            end do
        end do
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            hotstart_water_balance_vector(state_index) = real(exchange%catchment_q_current(i_catch), real32)
            !Runoff generated at catchment
        end do

        write (io_unit_water_balance_hotstart, rec=1) &
            & (hotstart_water_balance_vector(state_index), state_index=1, state_variable_count)
        deallocate (hotstart_water_balance_vector)

        close (io_unit_water_balance_hotstart)

        state_variable_count = (9*basin%catchment_count)
        ! Variables from inertial routing

        write (*, *) 'Writing Hydraulic State Variables for: ', hotstart_filename
        ! Values below are stored as real64.

        allocate (inertial_state_vector(state_variable_count))
        inquire (iolength=record_length) inertial_state_vector

        open (io_unit_inertial_hotstart, file=io%hotstart_input_directory//'inertial_state_'//trim(hotstart_filename)//'.bin', &
            & status='unknown', recl=record_length, form='UNFORMATTED', access='DIRECT')

        state_index = 0
        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = hydraulics%inertial_q(i_catch)
            !Streamflow at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = hydraulics%water_depth(i_catch)
            !Water depth at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = hydraulics%water_surface_elevation(i_catch)
            !Water elevation at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = hydraulics%previous_water_volume(i_catch)
            !Previous Water storage at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = hydraulics%current_water_volume(i_catch)
            !Actual Water storage at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = hydraulics%current_flooded_area(i_catch)
            !Flooded Area at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = real(hydraulics%stage_table_index(i_catch), real64)
            !index of Volume level at catchment (i_catch)
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = hydraulics%face_q(i_catch)
            !Streamflow coming (or leaving) the catchment through connections
        end do

        do i_catch = 1, basin%catchment_count
            state_index = state_index + 1
            inertial_state_vector(state_index) = hydraulics%neighbor_q(i_catch)
            !Updated flow for interconnections (signal can be positive or negative)
        end do

        write (io_unit_inertial_hotstart, rec=1) (inertial_state_vector(state_index), state_index=1, state_variable_count)

        deallocate (inertial_state_vector)
        close (io_unit_inertial_hotstart)

        return
    end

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
