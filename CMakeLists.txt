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
    src/simulation/runner.f90
)

set(MGB_VARIABLE_SOURCES
    src/common/vars/attributes.f90
    src/common/vars/config.f90
    src/common/vars/forcing.f90
    src/common/vars/parameters.f90
    src/common/vars/state.f90
)

set(MGB_HYDROLOGY_SOURCES
    src/hydrology/catchment/canopy/interception.f90
    src/hydrology/catchment/canopy/storage_capacity.f90
    src/hydrology/catchment/catchment.f90
    src/hydrology/catchment/linear_stores.f90
    src/hydrology/catchment/open_water.f90
    src/hydrology/catchment/runoff_routing.f90
    src/hydrology/catchment/soil/single_layer.f90
    src/hydrology/catchment/soil/water_balance.f90
    src/hydrology/catchment/surface_energy/evapotranspiration.f90
    src/hydrology/catchment/surface_energy/penman_monteith.f90
    src/hydrology/catchment/surface_energy/radiation.f90
    src/hydrology/catchment/surface_energy/surface_radiation_balance.f90
    src/hydrology/river/local_inertial/routing.f90
    src/hydrology/river/muskingum_cunge/routing.f90
    src/hydrology/river/series.f90
    src/hydrology/river/local_inertial/lateral_connections.f90
    src/hydrology/river/local_inertial/boundary_conditions.f90
    src/hydrology/river/assimilation.f90
    src/hydrology/river/local_inertial/wind_stress.f90
)

set(MGB_IO_SOURCES
    src/io/configuration_io.f90
    src/io/hotstart_io.f90
    src/io/log_io.f90
    src/io/meteorological_io.f90
    src/io/output_io.f90
    src/io/series_io.f90
    src/io/connection_io.f90
    src/io/boundary_io.f90
    src/io/assimilation_io.f90
    src/io/wind_io.f90
    src/io/static_input_io.f90
)

add_library(mgb_core OBJECT
    ${MGB_COMMON_SOURCES}
    ${MGB_VARIABLE_SOURCES}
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

    add_executable(process_contracts tests/science/process_contracts.f90)
    target_link_libraries(process_contracts PRIVATE mgb_core)
    mgb_configure_fortran_target(process_contracts)
    add_test(NAME process_contracts COMMAND process_contracts)

    add_executable(river_coupling_contracts tests/science/river_coupling_contracts.f90)
    target_link_libraries(river_coupling_contracts PRIVATE mgb_core)
    mgb_configure_fortran_target(river_coupling_contracts)
    add_test(NAME river_coupling_contracts COMMAND river_coupling_contracts)

    add_executable(output_independence_contracts tests/science/output_independence_contracts.f90)
    target_link_libraries(output_independence_contracts PRIVATE mgb_core)
    mgb_configure_fortran_target(output_independence_contracts)
    add_test(NAME output_independence_contracts COMMAND output_independence_contracts)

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
    set(MGB_RS_REGRESSION_FIXTURES_DIR "" CACHE PATH "Verified extracted RS-hydro fixtures (offline)")
    set(mgb_fixture_arguments)
    set(mgb_rs_fixture_arguments)
    if(MGB_RS_REGRESSION_FIXTURES_DIR)
        list(APPEND mgb_rs_fixture_arguments --fixtures-dir "${MGB_RS_REGRESSION_FIXTURES_DIR}")
    endif()
    if(MGB_REGRESSION_FIXTURES_DIR)
        list(APPEND mgb_fixture_arguments --fixtures-dir "${MGB_REGRESSION_FIXTURES_DIR}")
    endif()
    if(MGB_REGRESSION_CACHE_DIR)
        list(APPEND mgb_fixture_arguments --cache-dir "${MGB_REGRESSION_CACHE_DIR}")
        list(APPEND mgb_rs_fixture_arguments --cache-dir "${MGB_REGRESSION_CACHE_DIR}")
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

    foreach(method IN ITEMS inertial muskingum)
        add_test(
            NAME regression_rs_hydro_${method}
            COMMAND ${Python3_EXECUTABLE}
                    ${CMAKE_SOURCE_DIR}/tests/regression/run_regression.py
                    --case-dir ${CMAKE_SOURCE_DIR}/tests/regression/rs_hydro_${method}
                    --exe $<TARGET_FILE:mgb_model>
                    ${mgb_rs_fixture_arguments}
        )
    endforeach()
endif()
