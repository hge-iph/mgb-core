module connection_io

    use, intrinsic :: iso_fortran_env, only: &
        & real64, &
        & iostat_end, &
        & iostat_eor
    use, intrinsic :: ieee_arithmetic, only: &
        & ieee_is_finite
    use config, only: &
        & input_directory, &
        & catchment_count, &
        & first_subbasin, &
        & last_subbasin, &
        & routing_method
    use attributes, only: &
        & bankfull_depth, &
        & catchment_subbasin
    use parameters, only: &
        & connection_count, &
        & connection_id, &
        & connection_from_catchment, &
        & connection_to_catchment, &
        & connection_mode, &
        & connection_width, &
        & connection_distance, &
        & connection_manning_n, &
        & connection_sill_elevation, &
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
    character(*), parameter :: state_version = 'MGB_CONNECTION_STATE_V1'
    character(*), parameter :: state_header = &
        & 'connection_id from to mode width_m distance_m manning_n sill_elevation_m discharge_m3_s'

contains

    subroutine read_connection_table( &
        & discharge)
        real(real64), allocatable, intent(out) :: discharge(:)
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

        open (newunit=input_unit, file=input_directory//'floodplain_connections.txt', &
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
        connection_count = count
        allocate (connection_id(count))
        allocate (connection_from_catchment(count))
        allocate (connection_to_catchment(count))
        allocate (connection_mode(count))
        allocate (connection_width(count))
        allocate (connection_distance(count))
        allocate (connection_manning_n(count))
        allocate (connection_sill_elevation(count))
        allocate (discharge(count))
        discharge = 0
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
            read (line, *, iostat=status) id_text, connection_from_catchment(i_face), connection_to_catchment(i_face), &
                & mode_text, connection_width(i_face), connection_distance(i_face), connection_manning_n(i_face), &
                & connection_sill_elevation(i_face)
            if (status /= 0) error stop 'Invalid lateral connection record'
            if (len_trim(id_text) == 0 .or. len_trim(id_text) > 64) error stop 'Invalid connection ID length'
            connection_id(i_face) = id_text
            if (any(connection_id(1:i_face - 1) == id_text)) error stop 'Duplicate connection ID'
            select case (trim(mode_text))
            case ('open')
                connection_mode(i_face) = connection_open
            case ('overbank')
                connection_mode(i_face) = connection_overbank
            case default
                error stop 'Connection mode must be open or overbank'
            end select
            if (connection_from_catchment(i_face) == connection_to_catchment(i_face)) &
                & error stop 'Connection endpoints must differ'
            do endpoint = 1, 2
                i_catch = connection_from_catchment(i_face)
                if (endpoint == 2) i_catch = connection_to_catchment(i_face)
                if (i_catch < 1 .or. i_catch > catchment_count) error stop 'Connection catchment outside core ordering'
                if (catchment_subbasin(i_catch) < first_subbasin .or. &
                    & catchment_subbasin(i_catch) > last_subbasin) &
                    & error stop 'Connection catchment outside active domain'
                if (routing_method(i_catch) /= 1) error stop 'Face endpoints require inertial routing'
                if (.not. ieee_is_finite(bankfull_depth(i_catch))) error stop 'Nonfinite bankfull depth'
                if (bankfull_depth(i_catch) < 0) error stop 'Negative bankfull depth'
            end do
            if (.not. ieee_is_finite(connection_width(i_face)) .or. &
                & .not. ieee_is_finite(connection_distance(i_face)) .or. &
                & .not. ieee_is_finite(connection_manning_n(i_face)) .or. &
                & .not. ieee_is_finite(connection_sill_elevation(i_face))) error stop 'Nonfinite connection geometry'
            if (connection_width(i_face) <= 0 .or. connection_distance(i_face) <= 0 .or. &
                & connection_manning_n(i_face) <= 0) error stop 'Connection width, distance and Manning n must be positive'
        end do
        close (input_unit)
    end subroutine read_connection_table

    subroutine read_connection_state( &
        & directory, &
        & date_text, &
        & face_q)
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
        call read_state_line( &
            & input_unit, &
            & line, &
            & found)
        if (.not. found) error stop 'Missing connection restart version'
        if (trim(line) /= state_version) error stop 'Unsupported connection restart version'
        do
            call read_state_line( &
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

    subroutine read_state_line( &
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
    end subroutine read_state_line

    pure integer function find_connection( &
        & id_text) result(connection_index)
        character(*), intent(in) :: id_text
        integer :: i_face

        connection_index = 0
        do i_face = 1, connection_count
            if (connection_id(i_face) /= id_text) cycle
            connection_index = i_face
            return
        end do
    end function find_connection

end module connection_io
