from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
from check_fortran_architecture import RIVER_PATHS, check_tree  # noqa: E402


class ArchitectureCheckerTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary_directory = tempfile.TemporaryDirectory()
        self.src = Path(self.temporary_directory.name) / "src"
        self.write("simulation/main.f90", "program mgb_model\nimplicit none\nend program\n")

    def tearDown(self) -> None:
        self.temporary_directory.cleanup()

    def write(self, relative: str, text: str) -> None:
        match = next((name for name in RIVER_PATHS if f"module {name}\n" in text.lower()), None)
        if match and relative.startswith("hydrology/"):
            relative = RIVER_PATHS[match]
        path = self.src / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    @staticmethod
    def behavior_module(name: str, body: str = "") -> str:
        return f"module {name}\nimplicit none\nprivate\npublic :: value\ninteger, parameter :: value = 1\n{body}\nend module\n"

    @staticmethod
    def vars_module(name: str, body: str = "integer :: value") -> str:
        return f"module {name}\nimplicit none\nsave\n{body}\nend module\n"

    def test_mixed_case_keywords_and_names(self) -> None:
        module = self.behavior_module("DaTe_TiMe").replace("module", "MoDuLe")
        self.write("common/date_time.f90", module)
        self.assertEqual([], check_tree(self.src))

    def test_all_vars_modules_are_accepted(self) -> None:
        for name in ("attributes", "config", "forcing", "parameters", "state"):
            self.write(f"common/vars/{name}.f90", self.vars_module(name))
        self.assertEqual([], check_tree(self.src))

    def test_all_hydrology_modules_are_accepted(self) -> None:
        for name in ("catchment", "river_muskingum", "river_inertial", "river_inertial_boundary_conditions", "river_assimilation", "river_series", "river_inertial_wind_stress"):
            self.write(f"hydrology/{name}.f90", self.behavior_module(name))
        self.assertEqual([], check_tree(self.src))

    def test_continued_use_only_is_accepted(self) -> None:
        self.write("common/vars/state.f90", self.vars_module("state"))
        body = "use state, only: &\n  value\n"
        self.write("io/configuration_io.f90", self.behavior_module("configuration_io", body))
        self.assertEqual([], check_tree(self.src))

    def test_intrinsic_and_compiler_modules_are_external(self) -> None:
        body = "use, intrinsic :: iso_fortran_env, only: real64\nuse omp_lib\n"
        self.write("hydrology/river_inertial.f90", self.behavior_module("river_inertial", body))
        self.assertEqual([], check_tree(self.src))

    def test_hydrology_may_use_vars(self) -> None:
        self.write("common/vars/parameters.f90", self.vars_module("parameters"))
        body = "use parameters, only: value\n"
        self.write("hydrology/catchment.f90", self.behavior_module("catchment", body))
        self.assertEqual([], check_tree(self.src))

    def test_river_helpers_have_explicit_dependencies(self) -> None:
        for consumer, dependency in (
            ("river_inertial", "river_inertial_boundary_conditions"),
            ("river_inertial", "river_inertial_wind_stress"),
            ("river_muskingum", "river_assimilation"),
            ("river_inertial_boundary_conditions", "river_series"),
            ("river_assimilation", "river_series"),
            ("river_inertial", "river_assimilation"),
            ("river_inertial_wind_stress", "river_series"),
        ):
            with self.subTest(consumer=consumer, dependency=dependency):
                self.write(f"hydrology/{dependency}.f90", self.behavior_module(dependency))
                self.write(f"hydrology/{consumer}.f90", self.behavior_module(
                    consumer, f"use {dependency}, only: value\n"))
                self.assertEqual([], check_tree(self.src))

    def test_muskingum_may_not_import_wind_calculation(self) -> None:
        self.write("hydrology/wind.f90", self.behavior_module("river_inertial_wind_stress"))
        self.write("hydrology/muskingum.f90", self.behavior_module(
            "river_muskingum", "use river_inertial_wind_stress, only: value\n"))
        self.assertTrue(any("forbidden dependency" in error for error in check_tree(self.src)))

    def test_only_forcing_readers_may_import_series_io(self) -> None:
        self.write("io/series_io.f90", self.behavior_module("series_io"))
        for name in ("boundary_io", "assimilation_io", "wind_io", "hotstart_io"):
            self.write(f"io/{name}.f90", self.behavior_module(name, "use series_io, only: value\n"))
        self.assertEqual([], check_tree(self.src))
        self.write("io/output_io.f90", self.behavior_module("output_io", "use series_io, only: value\n"))
        self.assertTrue(any("forbidden dependency" in error for error in check_tree(self.src)))

    def test_hydrology_may_not_call_another_hydrology_module(self) -> None:
        self.write("hydrology/catchment.f90", self.behavior_module("catchment"))
        body = "use catchment, only: value\n"
        self.write("hydrology/river_inertial.f90", self.behavior_module("river_inertial", body))
        self.assertTrue(any("forbidden dependency" in error for error in check_tree(self.src)))

    def test_river_module_location_is_enforced(self):
        # Bypass write()'s normal fixture placement to exercise a misplaced module.
        path = self.src / "hydrology/river/misplaced.f90"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(self.behavior_module("river_inertial"))
        self.assertTrue(any("must be below" in error for error in check_tree(self.src)))

    def test_shared_and_muskingum_modules_cannot_import_inertial_helpers(self):
        for consumer in ("river_assimilation", "river_series", "river_muskingum"):
            for helper in ("river_inertial_boundary_conditions", "river_inertial_lateral_connections",
                           "river_inertial_wind_stress", "river_inertial"):
                with self.subTest(consumer=consumer, helper=helper):
                    for path in (self.src / "hydrology").rglob("*.f90"):
                        path.unlink()
                    self.write(RIVER_PATHS[helper], self.behavior_module(helper))
                    self.write(RIVER_PATHS[consumer], self.behavior_module(consumer,
                               f"use {helper}, only: value\n"))
                    expected = f"forbidden dependency {consumer} -> {helper}"
                    self.assertTrue(any(expected in error for error in check_tree(self.src)))

    def test_routing_methods_cannot_import_each_other(self):
        for consumer, dependency in (("river_inertial", "river_muskingum"),
                                     ("river_muskingum", "river_inertial")):
            with self.subTest(consumer=consumer):
                for path in (self.src / "hydrology").rglob("*.f90"):
                    path.unlink()
                self.write(RIVER_PATHS[dependency], self.behavior_module(dependency))
                self.write(RIVER_PATHS[consumer], self.behavior_module(consumer,
                           f"use {dependency}, only: value\n"))
                expected = f"forbidden dependency {consumer} -> {dependency}"
                self.assertTrue(any(expected in error for error in check_tree(self.src)))

    def test_application_approved_dependencies_are_accepted(self) -> None:
        for name in ("attributes", "config", "forcing", "parameters", "state"):
            self.write(f"common/vars/{name}.f90", self.vars_module(name))
        self.write("io/configuration_io.f90", self.behavior_module("configuration_io"))
        self.write("io/log_io.f90", self.behavior_module("log_io"))
        self.write("simulation/runner.f90", self.behavior_module("runner"))
        self.write(
            "simulation/main.f90",
            "program mgb_model\n"
            "use attributes, only: value\n"
            "use config, only: value\n"
            "use forcing, only: value\n"
            "use parameters, only: value\n"
            "use state, only: value\n"
            "use configuration_io, only: value\n"
            "use log_io, only: value\n"
            "use runner, only: value\n"
            "implicit none\n"
            "end program\n",
        )
        self.assertEqual([], check_tree(self.src))

    def test_application_may_not_depend_on_hydrology(self) -> None:
        self.write("hydrology/catchment.f90", self.behavior_module("catchment"))
        self.write(
            "simulation/main.f90",
            "program mgb_model\n"
            "use catchment, only: value\n"
            "implicit none\n"
            "end program\n",
        )
        self.assertTrue(any("forbidden dependency application -> catchment" in error
                            for error in check_tree(self.src)))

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
                            for error in check_tree(self.src)))

    def test_vars_may_not_depend_on_project_modules(self) -> None:
        self.write("common/date_time.f90", self.behavior_module("date_time"))
        body = "use date_time, only: value\ninteger :: stored_value"
        self.write("common/vars/state.f90", self.vars_module("state", body))
        self.assertTrue(any("forbidden dependency" in error for error in check_tree(self.src)))

    def test_unrestricted_project_use_is_rejected(self) -> None:
        self.write("common/vars/state.f90", self.vars_module("state"))
        body = self.behavior_module("configuration_io", "use state\n")
        self.write("io/configuration_io.f90", body)
        self.assertTrue(any("requires an only list" in error for error in check_tree(self.src)))

    def test_vars_module_must_be_default_public(self) -> None:
        self.write("common/vars/state.f90", self.vars_module("state", "private\ninteger :: value"))
        self.assertTrue(any("default public" in error for error in check_tree(self.src)))

    def test_vars_module_may_not_define_named_type(self) -> None:
        body = "type :: model_state\ninteger :: value\nend type model_state"
        self.write("common/vars/state.f90", self.vars_module("state", body))
        self.assertTrue(any("named types" in error for error in check_tree(self.src)))

    def test_behavior_module_requires_default_private(self) -> None:
        text = self.behavior_module("catchment").replace("private\n", "")
        self.write("hydrology/catchment.f90", text)
        self.assertTrue(any("default private" in error for error in check_tree(self.src)))

    def test_saved_procedure_local_is_rejected(self) -> None:
        body = "contains\nsubroutine compute\nreal, save :: factor = 0.0\nend subroutine"
        self.write("hydrology/radiation.f90", self.behavior_module("radiation", body))
        self.assertTrue(any("saved mutable state" in error for error in check_tree(self.src)))

    def test_implicitly_saved_procedure_local_is_rejected(self) -> None:
        body = "contains\nsubroutine compute\nreal :: factor = 0.0\nend subroutine"
        self.write("hydrology/radiation.f90", self.behavior_module("radiation", body))
        self.assertTrue(any("implicit saved state" in error for error in check_tree(self.src)))

    def test_all_initialized_local_forms_are_rejected(self) -> None:
        for declaration in ("type(memory) :: cache = memory(0.0)", "real, pointer :: cache => null()",
                            "class(memory), pointer :: cache => null()",
                            "procedure(compute), pointer :: callback => null()",
                            "integer :: n; data n /1/", "save", "real, save :: factor"):
            with self.subTest(declaration=declaration):
                self.write("hydrology/radiation.f90", self.behavior_module(
                    "radiation", f"contains\nsubroutine compute\n{declaration}\nend subroutine"))
                self.assertTrue(any("saved" in error for error in check_tree(self.src)))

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
        self.assertEqual([], check_tree(self.src))

    def test_data_array_assignments_are_distinct_from_data_initialization(self) -> None:
        for statement, saved in (("data(1) = 1", False), ("data(1) = f(value=1)", False),
                                 ("data (values(i), i=1,3) /3*1/", True)):
            with self.subTest(statement=statement):
                self.write("hydrology/radiation.f90", self.behavior_module(
                    "radiation", f"contains\nsubroutine compute\ninteger :: data(3)\n{statement}\nend subroutine"))
                self.assertEqual(saved, any("saved" in error for error in check_tree(self.src)))

    def test_quoted_parentheses_in_type_selectors_preserve_save_detection(self) -> None:
        for attributes, saved in (("", False), (", save", True)):
            with self.subTest(attributes=attributes):
                body = f"contains\nsubroutine compute\ncharacter(len=len(')::(')){attributes} :: text\nend subroutine"
                self.write("hydrology/radiation.f90", self.behavior_module("radiation", body))
                self.assertEqual(saved, any("saved" in error for error in check_tree(self.src)))

    def test_process_may_call_its_method(self) -> None:
        self.write("hydrology/soil.f90", self.behavior_module("soil_water_balance", "use soil_single_layer, only: value"))
        self.write("hydrology/method.f90", self.behavior_module("soil_single_layer"))
        self.assertEqual([], check_tree(self.src))

    def test_module_cycle_is_rejected(self) -> None:
        self.write("simulation/runner.f90", self.behavior_module("runner", "use catchment, only: value"))
        self.write("hydrology/catchment.f90", self.behavior_module("catchment", "use runner, only: value"))
        self.assertTrue(any("circular module dependency" in error for error in check_tree(self.src)))

    def test_external_procedure(self) -> None:
        self.write("common/orphan.f90", "subroutine orphan\nimplicit none\nend subroutine\n")
        self.assertTrue(any("external project procedure" in error for error in check_tree(self.src)))


if __name__ == "__main__":
    unittest.main()
