from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
from check_fortran_architecture import PROCESS_MODULES, check_tree  # noqa: E402


class ArchitectureCheckerTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary_directory = tempfile.TemporaryDirectory()
        self.src = Path(self.temporary_directory.name) / "src"
        self.process_modules = {**PROCESS_MODULES, **{
            name: () for name in ("radiation", "interception", "river_muskingum", "river_inertial", "reservoirs")
        }}
        self.write("simulation/main.f90", "program mgb_model\nimplicit none\nend program\n")

    def check(self) -> list[str]:
        return check_tree(self.src, self.process_modules)

    def tearDown(self) -> None:
        self.temporary_directory.cleanup()

    def write(self, relative: str, text: str) -> None:
        path = self.src / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    @staticmethod
    def behavior_module(name: str, body: str = "") -> str:
        return f"module {name}\nimplicit none\nprivate\npublic :: value\ninteger, parameter :: value = 1\n{body}\nend module\n"

    @staticmethod
    def type_module(name: str, body: str = "integer, parameter :: value = 1") -> str:
        return f"module {name}\nimplicit none\nprivate\npublic :: value\n{body}\nend module\n"

    def test_river_method_isolation(self) -> None:
        for consumer, dependency in (
            ("river_muskingum_cunge", "river_wind_stress"),
            ("river_local_inertial", "river_muskingum_cunge"),
            ("river_series", "river_local_inertial"),
            ("river_prescribed_boundary", "river_flow_acceptance"),
            ("river_channel_routing", "river_lateral_connections"),
        ):
            with self.subTest(consumer=consumer, dependency=dependency):
                self.write(f"hydrology/{dependency}.f90", self.behavior_module(dependency))
                self.write(f"hydrology/{consumer}.f90", self.behavior_module(consumer, f"use {dependency}, only: value"))
                self.assertTrue(any("forbidden dependency" in error for error in self.check()))
                (self.src / f"hydrology/{consumer}.f90").unlink()
                (self.src / f"hydrology/{dependency}.f90").unlink()

    def test_river_facade_method_entrypoints_and_shared_boundary(self) -> None:
        for name in ("river_muskingum_cunge", "river_local_inertial", "river_prescribed_boundary"):
            self.write(f"hydrology/{name}.f90", self.behavior_module(name))
        body = "use river_muskingum_cunge, only: value\nuse river_local_inertial, only: value\nuse river_prescribed_boundary, only: value"
        self.write("hydrology/channel_routing.f90", self.behavior_module("river_channel_routing", body))
        self.assertEqual([], self.check())

    def test_mixed_case_keywords_and_names(self) -> None:
        module = self.behavior_module("DaTe_TiMe").replace("module", "MoDuLe")
        self.write("common/date_time.f90", module)
        self.assertEqual([], self.check())

    def test_all_type_modules_are_accepted(self) -> None:
        for name in ("configuration_types", "geometry_types", "meteorology_types", "land_types", "river_types", "reservoir_types", "diagnostics_types"):
            self.write(f"common/types/{name.removesuffix('_types')}.f90", self.type_module(name))
        self.assertEqual([], self.check())

    def test_all_hydrology_modules_are_accepted(self) -> None:
        for name in ("radiation", "interception", "river_muskingum", "river_inertial", "reservoirs"):
            self.write(f"hydrology/{name}.f90", self.behavior_module(name))
        self.assertEqual([], self.check())

    def test_continued_use_only_is_accepted(self) -> None:
        self.write("common/types/land.f90", self.type_module("land_types"))
        body = "use land_types, only: &\n  value\n"
        self.write("io/configuration_io.f90", self.behavior_module("configuration_io", body))
        self.assertEqual([], self.check())

    def test_intrinsic_and_compiler_modules_are_external(self) -> None:
        body = "use, intrinsic :: iso_fortran_env, only: real64\nuse omp_lib\n"
        self.write("hydrology/river_inertial.f90", self.behavior_module("river_inertial", body))
        self.assertEqual([], self.check())

    def test_hydrology_may_use_types(self) -> None:
        self.write("common/types/river.f90", self.type_module("river_types"))
        body = "use river_types, only: value\n"
        self.write("hydrology/radiation.f90", self.behavior_module("radiation", body))
        self.assertEqual([], self.check())

    def test_hydrology_may_not_call_another_hydrology_module(self) -> None:
        self.write("hydrology/radiation.f90", self.behavior_module("radiation"))
        body = "use radiation, only: value\n"
        self.write("hydrology/river_inertial.f90", self.behavior_module("river_inertial", body))
        self.assertTrue(any("forbidden dependency" in error for error in self.check()))

    def test_application_approved_dependencies_are_accepted(self) -> None:
        for name in ("configuration_types", "geometry_types", "meteorology_types", "land_types", "river_types", "reservoir_types", "diagnostics_types"):
            self.write(f"common/types/{name.removesuffix('_types')}.f90", self.type_module(name))
        self.write("io/configuration_io.f90", self.behavior_module("configuration_io"))
        self.write("io/log_io.f90", self.behavior_module("log_io"))
        self.write("simulation/runner.f90", self.behavior_module("runner"))
        self.write(
            "simulation/main.f90",
            "program mgb_model\n"
            "use geometry_types, only: value\n"
            "use configuration_types, only: value\n"
            "use meteorology_types, only: value\n"
            "use river_types, only: value\n"
            "use land_types, only: value\n"
            "use configuration_io, only: value\n"
            "use log_io, only: value\n"
            "use runner, only: value\n"
            "implicit none\n"
            "end program\n",
        )
        self.assertEqual([], self.check())

    def test_application_may_not_depend_on_hydrology(self) -> None:
        self.write("hydrology/radiation.f90", self.behavior_module("radiation"))
        self.write(
            "simulation/main.f90",
            "program mgb_model\n"
            "use radiation, only: value\n"
            "implicit none\n"
            "end program\n",
        )
        self.assertTrue(any("forbidden dependency application -> radiation" in error
                            for error in self.check()))

    def test_application_may_not_depend_on_runtime_io(self) -> None:
        self.write("io/meteorological_io.f90", self.behavior_module("meteorological_io"))
        self.write(
            "simulation/main.f90",
            "program mgb_model\n"
            "use meteorological_io, only: value\n"
            "implicit none\n"
            "end program\n",
        )
        self.assertTrue(any("forbidden dependency application -> meteorological_io" in error
                            for error in self.check()))

    def test_types_may_not_depend_on_project_modules(self) -> None:
        self.write("common/date_time.f90", self.behavior_module("date_time"))
        body = "use date_time, only: value\ninteger :: stored_value"
        self.write("common/types/land.f90", self.type_module("land_types", body))
        self.assertTrue(any("forbidden dependency" in error for error in self.check()))

    def test_unrestricted_project_use_is_rejected(self) -> None:
        self.write("common/types/land.f90", self.type_module("land_types"))
        body = self.behavior_module("configuration_io", "use land_types\n")
        self.write("io/configuration_io.f90", body)
        self.assertTrue(any("requires an only list" in error for error in self.check()))

    def test_type_module_requires_default_private(self) -> None:
        text = self.type_module("land_types").replace("private\n", "")
        self.write("common/types/land.f90", text)
        self.assertTrue(any("default private" in error for error in self.check()))

    def test_type_module_defines_derived_type(self) -> None:
        body = "type :: soil_state\ninteger :: water\nend type soil_state"
        self.write("common/types/land.f90", self.type_module("land_types", body))
        self.assertEqual([], self.check())

    def test_behavior_module_requires_default_private(self) -> None:
        text = self.behavior_module("radiation").replace("private\n", "")
        self.write("hydrology/radiation.f90", text)
        self.assertTrue(any("default private" in error for error in self.check()))

    def test_new_method_in_process_directory_is_accepted(self) -> None:
        self.process_modules["soil"] = ("new_soil",)
        self.write("hydrology/soil/new_soil.f90", self.behavior_module("new_soil"))
        self.write("hydrology/soil/soil.f90", self.behavior_module("soil", "use new_soil, only: value"))
        self.assertEqual([], self.check())

    def test_coupling_imports_process_api(self) -> None:
        self.write("hydrology/soil/single_layer.f90", self.behavior_module("soil_single_layer"))
        self.write("simulation/steps/example.f90", self.behavior_module("example", "use soil_single_layer, only: value"))
        self.assertTrue(any("forbidden dependency" in error for error in self.check()))

    def test_method_cannot_call_another_process(self) -> None:
        self.write("hydrology/soil/new_soil.f90", self.behavior_module("new_soil"))
        self.write("hydrology/et/new_et.f90", self.behavior_module("new_et", "use new_soil, only: value"))
        self.assertTrue(any("forbidden dependency" in error for error in self.check()))

    def test_new_process_is_accepted(self) -> None:
        self.process_modules["snow"] = ()
        self.write("common/types/snow.f90", self.type_module("snow_types"))
        self.write("hydrology/snow/snow.f90", self.behavior_module("snow", "use snow_types, only: value"))
        self.assertEqual([], self.check())

    def test_type_modules_cannot_own_instances(self) -> None:
        self.write("common/types/land.f90", self.type_module("land_types", "integer :: global_water"))
        self.assertTrue(any("mutable storage" in error for error in self.check()))

    def test_saved_procedure_local_is_rejected(self) -> None:
        body = "contains\nsubroutine compute\nreal, save :: factor = 0.0\nend subroutine"
        self.write("hydrology/radiation.f90", self.behavior_module("radiation", body))
        self.assertTrue(any("saved mutable state" in error for error in self.check()))

    def test_implicitly_saved_procedure_local_is_rejected(self) -> None:
        body = "contains\nsubroutine compute\nreal :: factor = 0.0\nend subroutine"
        self.write("hydrology/radiation.f90", self.behavior_module("radiation", body))
        self.assertTrue(any("implicit saved state" in error for error in self.check()))

    def test_surface_energy_processes_remain_independent(self) -> None:
        pairs = (
            ("surface_energy_evapotranspiration", "surface_energy_surface_radiation_balance"),
            ("surface_energy_radiation", "surface_energy_penman_monteith"),
        )
        for consumer, dependency in pairs:
            with self.subTest(consumer=consumer):
                self.write(f"hydrology/surface_energy/{dependency}.f90", self.behavior_module(dependency))
                self.write(f"hydrology/surface_energy/{consumer}.f90",
                           self.behavior_module(consumer, f"use {dependency}, only: value"))
                self.assertTrue(any(f"forbidden dependency {consumer} -> {dependency}" in error
                                    for error in self.check()))

    def test_registered_process_helpers_are_accepted(self) -> None:
        self.process_modules["surface_energy_radiation"] += ("radiation_helper",)
        self.write("hydrology/surface_energy/helper.f90", self.behavior_module("radiation_helper"))
        self.write("hydrology/surface_energy/radiation.f90", self.behavior_module(
            "surface_energy_radiation", "use radiation_helper, only: value"))
        self.assertEqual([], self.check())

    def test_unregistered_hydrology_module_is_rejected(self) -> None:
        self.write("hydrology/surface_energy/helper.f90", self.behavior_module("unregistered_helper"))
        self.assertTrue(any("requires an explicit process owner" in error for error in self.check()))

    def test_mutable_module_declaration_forms_are_rejected(self) -> None:
        for declaration in ("integer counter", "double precision counter", "type(memory) :: cache",
                            "class(memory), allocatable :: cache", "procedure(compute), pointer :: callback"):
            with self.subTest(declaration=declaration):
                self.write("common/types/land.f90", self.type_module("land_types", declaration))
                self.assertTrue(any("module-level mutable storage" in error for error in self.check()))

    def test_all_initialized_local_forms_are_rejected(self) -> None:
        for declaration in ("type(memory) :: cache = memory(0.0)", "real, pointer :: cache => null()",
                            "class(memory), pointer :: cache => null()",
                            "procedure(compute), pointer :: callback => null()",
                            "integer :: n; data n /1/", "save", "real, save :: factor"):
            with self.subTest(declaration=declaration):
                self.write("hydrology/radiation.f90", self.behavior_module(
                    "radiation", f"contains\nsubroutine compute\n{declaration}\nend subroutine"))
                self.assertTrue(any("saved" in error for error in self.check()))

    def test_local_component_defaults_and_automatic_storage_are_accepted(self) -> None:
        body = """abstract interface
subroutine callback(argument)
integer :: argument
end subroutine
end interface
contains
subroutine compute
    type :: memory
        real :: value = 0.0
        real, pointer :: pointer => null()
    contains
        procedure :: method
    end type
    type(memory) :: cache
    real, pointer :: workspace
    character(len=10) :: message
    character(len=*), parameter :: text = 'quoted ! = ; and ''quote'''
    real, parameter :: factor = 1.0
    cache%value = factor
end subroutine"""
        self.write("hydrology/radiation.f90", self.behavior_module("radiation", body))
        self.assertEqual([], self.check())

    def test_separate_parameter_statements_have_explicit_diagnostic(self) -> None:
        self.write("common/types/land.f90", self.type_module(
            "land_types", "integer count\nparameter(count=1)"))
        self.assertTrue(any("separate PARAMETER statements" in error for error in self.check()))

    def test_data_array_assignments_are_distinct_from_data_initialization(self) -> None:
        for statement, saved in (("data(1) = 1", False), ("data(1) = f(value=1)", False),
                                 ("data (values(i), i=1,3) /3*1/", True)):
            with self.subTest(statement=statement):
                self.write("hydrology/radiation.f90", self.behavior_module(
                    "radiation", f"contains\nsubroutine compute\ninteger :: data(3)\n{statement}\nend subroutine"))
                self.assertEqual(saved, any("saved" in error for error in self.check()))

    def test_quoted_parentheses_in_type_selectors_preserve_save_detection(self) -> None:
        for attributes, saved in (("", False), (", save", True)):
            with self.subTest(attributes=attributes):
                body = f"contains\nsubroutine compute\ncharacter(len=len(')::(')){attributes} :: text\nend subroutine"
                self.write("hydrology/radiation.f90", self.behavior_module("radiation", body))
                self.assertEqual(saved, any("saved" in error for error in self.check()))

    def test_module_cycle_is_rejected(self) -> None:
        self.write("common/types/land.f90", self.type_module("land_types", "use river_types, only: value"))
        self.write("common/types/river.f90", self.type_module("river_types", "use land_types, only: value"))
        self.assertTrue(any("circular module dependency" in error for error in self.check()))

    def test_external_procedure(self) -> None:
        self.write("common/orphan.f90", "subroutine orphan\nimplicit none\nend subroutine\n")
        self.assertTrue(any("external project procedure" in error for error in self.check()))


if __name__ == "__main__":
    unittest.main()
