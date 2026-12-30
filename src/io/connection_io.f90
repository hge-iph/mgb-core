module connection_io

    use, intrinsic :: iso_fortran_env, only: &
        & real64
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

    character(*), parameter :: table_header = 'connection_id from to mode width_m distance_m manning_n sill_elevation_m'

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

end module connection_io
