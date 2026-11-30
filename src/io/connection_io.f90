module connection_io

    use, intrinsic :: iso_fortran_env, only: &
        & real64
    use, intrinsic :: ieee_arithmetic, only: &
        & ieee_is_finite
    use configuration_types, only: &
        & io_settings, &
        & run_settings
    use geometry_types, only: &
        & catchment_geometry, &
        & river_geometry
    use river_extension_types, only: &
        & connection_geometry, &
        & connection_state, &
        & connection_open, &
        & connection_overbank
    use series_io, only: &
        & read_data_line, &
        & count_tokens
    implicit none
    private
    public :: read_connection_table
    public :: read_connection_state
    public :: write_connection_state

    character(*), parameter :: table_header = 'connection_id from to mode width_m distance_m manning_n sill_elevation_m'
    character(*), parameter :: state_header = 'connection_id discharge_m3_s'

contains

    subroutine read_connection_table( &
        & io, &
        & settings, &
        & basin, &
        & channels, &
        & geometry, &
        & state)
        type(io_settings), intent(in) :: io
        type(run_settings), intent(in) :: settings
        type(catchment_geometry), intent(in) :: basin
        type(river_geometry), intent(in) :: channels
        type(connection_geometry), intent(out) :: geometry
        type(connection_state), intent(out) :: state
        integer :: input_unit
        integer :: status
        integer :: count
        integer :: i_face
        integer :: i_catch
        integer :: endpoint
        character(4096) :: line
        character(4096) :: id_text
        character(64) :: mode_text
        logical :: found

        open (newunit=input_unit, file=io%input_directory//'floodplain_connections.txt', &
            & status='old', action='read', iostat=status)
        if (status /= 0) error stop 'Cannot open floodplain_connections.txt'
        count = 0
        do
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            if (.not. found) exit
            if (trim(line) == table_header .and. count == 0) cycle
            count = count + 1
        end do
        if (count == 0) error stop 'Enabled lateral connections require at least one connection'
        geometry%count = count
        allocate (geometry%connection_id(count))
        allocate (geometry%from_catchment(count))
        allocate (geometry%to_catchment(count))
        allocate (geometry%mode(count))
        allocate (geometry%width(count))
        allocate (geometry%distance(count))
        allocate (geometry%manning_n(count))
        allocate (geometry%sill_elevation(count))
        allocate (state%discharge(count))
        state%discharge = 0
        rewind (input_unit)
        i_face = 0
        do
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            if (.not. found) exit
            if (trim(line) == table_header .and. i_face == 0) cycle
            i_face = i_face + 1
            if (count_tokens(line) /= 8) error stop 'Connection records require eight columns'
            if (scan(line, ',/*''"') > 0) error stop 'Connection columns use unquoted whitespace-separated tokens'
            read (line, *, iostat=status) id_text, geometry%from_catchment(i_face), geometry%to_catchment(i_face), &
                & mode_text, geometry%width(i_face), geometry%distance(i_face), geometry%manning_n(i_face), &
                & geometry%sill_elevation(i_face)
            if (status /= 0) error stop 'Invalid lateral connection record'
            if (len_trim(id_text) == 0 .or. len_trim(id_text) > 64) error stop 'Invalid connection ID length'
            geometry%connection_id(i_face) = id_text
            if (any(geometry%connection_id(1:i_face - 1) == id_text)) error stop 'Duplicate connection ID'
            select case (trim(mode_text))
            case ('open')
                geometry%mode(i_face) = connection_open
            case ('overbank')
                geometry%mode(i_face) = connection_overbank
            case default
                error stop 'Connection mode must be open or overbank'
            end select
            if (geometry%from_catchment(i_face) == geometry%to_catchment(i_face)) &
                & error stop 'Connection endpoints must differ'
            do endpoint = 1, 2
                i_catch = geometry%from_catchment(i_face)
                if (endpoint == 2) i_catch = geometry%to_catchment(i_face)
                if (i_catch < 1 .or. i_catch > basin%catchment_count) error stop 'Connection catchment outside core ordering'
                if (basin%catchment_subbasin(i_catch) < settings%first_subbasin .or. &
                    & basin%catchment_subbasin(i_catch) > settings%last_subbasin) &
                    & error stop 'Connection catchment outside active domain'
                if (.not. ieee_is_finite(channels%bankfull_depth(i_catch))) error stop 'Nonfinite bankfull depth'
                if (channels%bankfull_depth(i_catch) < 0) error stop 'Negative bankfull depth'
            end do
            if (.not. ieee_is_finite(geometry%width(i_face)) .or. &
                & .not. ieee_is_finite(geometry%distance(i_face)) .or. &
                & .not. ieee_is_finite(geometry%manning_n(i_face)) .or. &
                & .not. ieee_is_finite(geometry%sill_elevation(i_face))) error stop 'Nonfinite connection geometry'
            if (geometry%width(i_face) <= 0 .or. geometry%distance(i_face) <= 0 .or. &
                & geometry%manning_n(i_face) <= 0) error stop 'Connection width, distance and Manning n must be positive'
        end do
        close (input_unit)
    end subroutine read_connection_table

    subroutine read_connection_state( &
        & directory, &
        & date_text, &
        & geometry, &
        & state)
        character(*), intent(in) :: directory
        character(*), intent(in) :: date_text
        type(connection_geometry), intent(in) :: geometry
        type(connection_state), intent(inout) :: state
        integer :: input_unit
        integer :: status
        integer :: i_face
        integer :: record_count
        character(4096) :: line
        character(4096) :: id_text
        real(real64) :: q
        real(real64), allocatable :: discharge(:)
        logical, allocatable :: seen(:)
        logical :: found

        if (geometry%count == 0) return
        open (newunit=input_unit, file=directory//'connection_state_'//trim(date_text)//'.txt', &
            & status='old', action='read', iostat=status)
        if (status /= 0) error stop 'Missing lateral connection restart companion'
        allocate (discharge(geometry%count))
        allocate (seen(geometry%count))
        seen = .false.
        record_count = 0
        do
            call read_data_line( &
                & input_unit, &
                & line, &
                & found)
            if (.not. found) exit
            if (trim(line) == state_header .and. record_count == 0) cycle
            if (count_tokens(line) /= 2) error stop 'Connection restart records require ID and discharge'
            if (scan(line, ',/*''"') > 0) error stop 'Connection restart columns use unquoted whitespace-separated tokens'
            read (line, *, iostat=status) id_text, q
            if (status /= 0) error stop 'Invalid connection restart record'
            if (.not. ieee_is_finite(q)) error stop 'Nonfinite connection restart discharge'
            i_face = find_connection(geometry, id_text)
            if (i_face == 0) error stop 'Connection restart ID does not match configured connections'
            if (seen(i_face)) error stop 'Duplicate connection restart ID'
            seen(i_face) = .true.
            discharge(i_face) = q
            record_count = record_count + 1
        end do
        close (input_unit)
        if (.not. all(seen)) error stop 'Connection restart is missing configured IDs'
        if (allocated(state%discharge)) deallocate (state%discharge)
        call move_alloc(discharge, state%discharge)
    end subroutine read_connection_state

    subroutine write_connection_state( &
        & directory, &
        & date_text, &
        & geometry, &
        & state)
        character(*), intent(in) :: directory
        character(*), intent(in) :: date_text
        type(connection_geometry), intent(in) :: geometry
        type(connection_state), intent(in) :: state
        integer :: output_unit
        integer :: status
        integer :: i_face

        if (geometry%count == 0) return
        if (.not. allocated(state%discharge)) error stop 'Connection restart state is not allocated'
        if (size(state%discharge) /= geometry%count) error stop 'Connection restart state size mismatch'
        if (.not. all(ieee_is_finite(state%discharge))) error stop 'Nonfinite connection restart discharge'
        open (newunit=output_unit, file=directory//'connection_state_'//trim(date_text)//'.txt', &
            & status='replace', action='write', iostat=status)
        if (status /= 0) error stop 'Cannot write lateral connection restart companion'
        write (output_unit, '(a)') '# '//state_header
        do i_face = 1, geometry%count
            write (output_unit, '(a,1x,es25.17e3)', iostat=status) &
                & trim(geometry%connection_id(i_face)), state%discharge(i_face)
            if (status /= 0) error stop 'Cannot write lateral connection restart record'
        end do
        close (output_unit, iostat=status)
        if (status /= 0) error stop 'Cannot close lateral connection restart companion'
    end subroutine write_connection_state

    pure integer function find_connection( &
        & geometry, &
        & id_text) result(connection_index)
        type(connection_geometry), intent(in) :: geometry
        character(*), intent(in) :: id_text
        integer :: i_face

        connection_index = 0
        do i_face = 1, geometry%count
            if (geometry%connection_id(i_face) /= id_text) cycle
            connection_index = i_face
            return
        end do
    end function find_connection

end module connection_io
