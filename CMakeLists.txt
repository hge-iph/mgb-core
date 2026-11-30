cmake_minimum_required(VERSION 3.25)

project(MGBModel LANGUAGES Fortran)

include(CTest)
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
include(configure_fortran)

option(ENABLE_FORTRAN_DIAGNOSTICS "Enable opt-in Fortran compiler diagnostics" OFF)

if(NOT CMAKE_Fortran_COMPILER_ID MATCHES "GNU|IntelLLVM|Intel")
    message(FATAL_ERROR
        "Supported Fortran compilers are GNU Fortran and Intel Fortran. "
        "Current compiler: ${CMAKE_Fortran_COMPILER_ID}"
    )
endif()

find_package(OpenMP REQUIRED COMPONENTS Fortran)

set(CMAKE_Fortran_FLAGS_RELEASE "" CACHE STRING "Bootstrap release flags" FORCE)

set(MGB_COMMON_SOURCES
    src/common/date_time.f90
)

set(MGB_SIMULATION_SOURCES
    src/simulation/initialization.f90
    src/simulation/steps/advance.f90
    src/simulation/steps/land_step.f90
    src/simulation/steps/river_step.f90
    src/simulation/runner.f90
)

set(MGB_TYPE_SOURCES
    src/common/types/configuration.f90
    src/common/types/diagnostics.f90
    src/common/types/geometry.f90
    src/common/types/land.f90
    src/common/types/meteorology.f90
    src/common/types/river.f90
)

set(MGB_HYDROLOGY_SOURCES
    src/hydrology/catchment/runoff_routing.f90
    src/hydrology/canopy/interception.f90
    src/hydrology/surface_energy/radiation.f90
    src/hydrology/surface_energy/surface_radiation_balance.f90
    src/hydrology/canopy/storage_capacity.f90
    src/hydrology/surface_energy/evapotranspiration.f90
    src/hydrology/surface_energy/penman_monteith.f90
    src/hydrology/soil/water_balance.f90
    src/hydrology/soil/single_layer.f90
    src/hydrology/catchment/linear_stores.f90
    src/hydrology/river/inertial/flow_acceptance.f90
    src/hydrology/river/series.f90
    src/hydrology/river/boundary_conditions.f90
    src/hydrology/river/channel_routing.f90
    src/hydrology/river/muskingum_cunge/routing.f90
    src/hydrology/river/inertial/routing.f90
    src/hydrology/river/inertial/wind_stress.f90
    src/hydrology/river/inertial/lateral_connections.f90
)

set(MGB_IO_SOURCES
    src/io/boundary_output_io.f90
    src/io/series_io.f90
    src/io/boundary_io.f90
    src/io/wind_io.f90
    src/io/connection_io.f90
    src/io/file_units.f90
    src/io/configuration_io.f90
    src/io/log_io.f90
    src/io/static_input_io.f90
    src/io/meteorological_io.f90
    src/io/hotstart_io.f90
    src/io/output_io.f90
)

add_library(mgb_core OBJECT
    ${MGB_COMMON_SOURCES}
    ${MGB_TYPE_SOURCES}
    ${MGB_SIMULATION_SOURCES}
    ${MGB_HYDROLOGY_SOURCES}
    ${MGB_IO_SOURCES}
)
set_target_properties(mgb_core PROPERTIES
    Fortran_MODULE_DIRECTORY "${CMAKE_BINARY_DIR}/modules"
)
set(mgb_module_include_dir "${CMAKE_BINARY_DIR}/modules")
# Visual Studio's Intel Fortran projects append the active configuration.
if(CMAKE_GENERATOR MATCHES "^Visual Studio"
    AND CMAKE_Fortran_COMPILER_ID MATCHES "Intel")
    string(APPEND mgb_module_include_dir "/$<CONFIG>")
endif()
target_include_directories(mgb_core PUBLIC "${mgb_module_include_dir}")
mgb_configure_fortran_target(mgb_core)

add_executable(mgb_model src/simulation/main.f90)
target_link_libraries(mgb_model PRIVATE mgb_core)
mgb_configure_fortran_target(mgb_model)

if(BUILD_TESTING)
    find_package(Python3 COMPONENTS Interpreter REQUIRED)

    # Local RS data are intentionally supplied explicitly, outside the pinned fixture resolver.
    add_executable(rs_routing_driver tests/regression/rs_routing_driver.f90)
    target_link_libraries(rs_routing_driver PRIVATE mgb_core)
    mgb_configure_fortran_target(rs_routing_driver)

    add_executable(connection_contracts tests/science/connection_contracts.f90)
    target_link_libraries(connection_contracts PRIVATE mgb_core)
    mgb_configure_fortran_target(connection_contracts)
    add_test(NAME connection_contracts COMMAND connection_contracts)
    file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/test-runs/connection_contracts/input")
    set_tests_properties(connection_contracts PROPERTIES WORKING_DIRECTORY "${CMAKE_BINARY_DIR}/test-runs/connection_contracts")
    foreach(failure missing mismatch duplicate missing_id nonfinite_state nonfinite_geometry malformed_state repeated_state
            trailing_state overlong_state comment_state short_state old_format ids_only orientation endpoint mode width distance roughness sill
            invalid_geometry invalid_endpoint invalid_mode invalid_finite invalid_duplicate invalid_inactive invalid_repetition)
        add_test(NAME connection_reject_${failure} COMMAND connection_contracts ${failure})
        file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/test-runs/connection_reject_${failure}/input")
        set_tests_properties(connection_reject_${failure} PROPERTIES
            WILL_FAIL TRUE
            WORKING_DIRECTORY "${CMAKE_BINARY_DIR}/test-runs/connection_reject_${failure}")
    endforeach()

    add_executable(river_extensions_contracts tests/science/river_extensions_contracts.f90)
    target_link_libraries(river_extensions_contracts PRIVATE mgb_core)
    mgb_configure_fortran_target(river_extensions_contracts)
    add_test(NAME river_extensions_contracts COMMAND river_extensions_contracts)
    add_test(NAME river_reject_vertical_deficit COMMAND river_extensions_contracts vertical_deficit)
    set_tests_properties(river_reject_vertical_deficit PROPERTIES WILL_FAIL TRUE)

    add_executable(process_contracts tests/science/process_contracts.f90)
    target_link_libraries(process_contracts PRIVATE mgb_core)
    mgb_configure_fortran_target(process_contracts)
    add_test(NAME process_contracts COMMAND process_contracts)

    add_executable(muskingum_boundary_contracts tests/science/muskingum_boundary_contracts.f90)
    target_link_libraries(muskingum_boundary_contracts PRIVATE mgb_core)
    mgb_configure_fortran_target(muskingum_boundary_contracts)
    add_test(NAME muskingum_boundary_contracts COMMAND muskingum_boundary_contracts)
    file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/test-runs/muskingum_boundary_contracts/hotstart")
    set_tests_properties(muskingum_boundary_contracts PROPERTIES
        WORKING_DIRECTORY "${CMAKE_BINARY_DIR}/test-runs/muskingum_boundary_contracts")
    add_test(NAME hotstart_rewrite COMMAND muskingum_boundary_contracts restart_rewrite)
    file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/test-runs/hotstart_rewrite/hotstart")
    set_tests_properties(hotstart_rewrite PROPERTIES WORKING_DIRECTORY "${CMAKE_BINARY_DIR}/test-runs/hotstart_rewrite")
    foreach(failure missing configuration topology reaches malformed nonfinite trailing repetition null
            runoff_short runoff_long runoff_nonfinite inertial_short inertial_long inertial_nonfinite)
        add_test(NAME muskingum_reject_restart_${failure} COMMAND muskingum_boundary_contracts restart_${failure})
        file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/test-runs/muskingum_reject_restart_${failure}/hotstart")
        set_tests_properties(muskingum_reject_restart_${failure} PROPERTIES WILL_FAIL TRUE
            WORKING_DIRECTORY "${CMAKE_BINARY_DIR}/test-runs/muskingum_reject_restart_${failure}")
    endforeach()

    add_executable(boundary_contracts tests/science/boundary_contracts.f90)
    target_link_libraries(boundary_contracts PRIVATE mgb_core)
    mgb_configure_fortran_target(boundary_contracts)
    add_test(NAME boundary_contracts COMMAND boundary_contracts)

    add_executable(boundary_io_driver tests/science/boundary_io_driver.f90)
    target_link_libraries(boundary_io_driver PRIVATE mgb_core)
    mgb_configure_fortran_target(boundary_io_driver)
    add_test(
        NAME boundary_io_contracts
        COMMAND ${Python3_EXECUTABLE} ${CMAKE_SOURCE_DIR}/tests/science/test_boundary_io.py
                $<TARGET_FILE:boundary_io_driver>
    )

    add_executable(river_coupling_contracts tests/science/river_coupling_contracts.f90)
    target_link_libraries(river_coupling_contracts PRIVATE mgb_core)
    mgb_configure_fortran_target(river_coupling_contracts)
    add_test(NAME river_coupling_contracts COMMAND river_coupling_contracts)

    add_executable(output_independence_contracts tests/science/output_independence_contracts.f90)
    target_link_libraries(output_independence_contracts PRIVATE mgb_core)
    mgb_configure_fortran_target(output_independence_contracts)
    add_test(NAME output_independence_contracts COMMAND output_independence_contracts)

    add_executable(wind_contracts tests/science/wind_contracts.f90)
    target_link_libraries(wind_contracts PRIVATE mgb_core)
    mgb_configure_fortran_target(wind_contracts)
    add_test(NAME wind_contracts COMMAND wind_contracts)
    add_test(
        NAME wind_io_contracts
        COMMAND ${Python3_EXECUTABLE} ${CMAKE_SOURCE_DIR}/tests/io/test_wind_io.py $<TARGET_FILE:wind_contracts>
    )

    add_test(
        NAME architecture
        COMMAND ${Python3_EXECUTABLE} ${CMAKE_SOURCE_DIR}/scripts/check_fortran_architecture.py
    )

    add_executable(model_settings_driver tests/model_settings/driver.f90)
    target_link_libraries(model_settings_driver PRIVATE mgb_core)
    set_target_properties(model_settings_driver PROPERTIES
        Fortran_MODULE_DIRECTORY "${CMAKE_BINARY_DIR}/test-modules"
    )
    mgb_configure_fortran_target(model_settings_driver)
    # Check nondefault substep dimensions and endpoints at runtime.
    if(CMAKE_Fortran_COMPILER_ID STREQUAL "GNU")
        target_compile_options(model_settings_driver PRIVATE -fcheck=bounds)
    elseif(WIN32)
        target_compile_options(model_settings_driver PRIVATE /check:bounds)
    else()
        target_compile_options(model_settings_driver PRIVATE -check bounds)
    endif()
    add_test(NAME model_settings
        COMMAND ${Python3_EXECUTABLE} ${CMAKE_SOURCE_DIR}/tests/model_settings/test_model_settings.py
                --driver $<TARGET_FILE:model_settings_driver>
    )

    set(MGB_REGRESSION_FIXTURES_DIR "" CACHE PATH "Verified extracted regression fixtures (offline)")
    set(MGB_REGRESSION_CACHE_DIR "" CACHE PATH "Regression release archive cache")
    set(mgb_fixture_arguments)
    if(MGB_REGRESSION_FIXTURES_DIR)
        list(APPEND mgb_fixture_arguments --fixtures-dir "${MGB_REGRESSION_FIXTURES_DIR}")
    endif()
    if(MGB_REGRESSION_CACHE_DIR)
        list(APPEND mgb_fixture_arguments --cache-dir "${MGB_REGRESSION_CACHE_DIR}")
    endif()

    add_test(
        NAME regression_harness
        COMMAND ${Python3_EXECUTABLE} -m unittest discover -s ${CMAKE_SOURCE_DIR}/tests/regression
    )

    add_test(
        NAME regression_magdalena_inertial
        COMMAND ${Python3_EXECUTABLE}
                ${CMAKE_SOURCE_DIR}/tests/regression/run_regression.py
                --case-dir ${CMAKE_SOURCE_DIR}/tests/regression/magdalena_inertial
                --exe $<TARGET_FILE:mgb_model>
                ${mgb_fixture_arguments}
    )

    add_test(
        NAME regression_magdalena_muskingum
        COMMAND ${Python3_EXECUTABLE}
                ${CMAKE_SOURCE_DIR}/tests/regression/run_regression.py
                --case-dir ${CMAKE_SOURCE_DIR}/tests/regression/magdalena_muskingum
                --exe $<TARGET_FILE:mgb_model>
                ${mgb_fixture_arguments}
    )
    add_test(
        NAME river_extensions_runtime
        COMMAND ${Python3_EXECUTABLE} ${CMAKE_SOURCE_DIR}/tests/integration/test_river_extensions.py
                $<TARGET_FILE:mgb_model> ${mgb_fixture_arguments}
    )
endif()
