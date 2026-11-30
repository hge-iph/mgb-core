#!/usr/bin/env python3
"""Check the repository's deliberately small free-form Fortran architecture.

This is a policy checker, not a general Fortran parser. It supports the source
forms used below ``src``: case-insensitive free-form statements, ``&``
continuations, ordinary modules/programs, contained procedures, visibility
statements, and ``use`` with optional intrinsic qualifiers and renames.
Compiler modules such as ``omp_lib`` and ``ifport`` are ignored because only
imports resolving to project modules are architecture edges.
"""

from __future__ import annotations

import argparse
import re
from dataclasses import dataclass
from pathlib import Path

from fortran_syntax import code_part, split_top_level


ROOT = Path(__file__).resolve().parents[1]

CLASSIFICATION = {
    "date_time": "common", "interpolation": "common", "runtime_support": "common",
    "configuration_types": "types", "geometry_types": "types",
    "meteorology_types": "types", "land_types": "types", "river_types": "types",
    "reservoir_types": "types", "diagnostics_types": "types",
    "radiation": "hydrology", "interception": "hydrology",
    "evapotranspiration": "hydrology", "penman_monteith": "hydrology",
    "soil": "hydrology", "mgb_soil": "hydrology",
    "catchment_routing": "hydrology", "river_muskingum": "hydrology",
    "river_inertial": "hydrology", "reservoirs": "hydrology",
    "configuration_io": "io", "log_io": "io", "static_input_io": "io",
    "meteorological_io": "io", "reservoir_io": "io", "hotstart_io": "io", "output_io": "io",
    "file_units": "io", "runner": "runner", "advance": "steps", "land_step": "steps",
    "river_step": "steps", "routing": "hydrology",
    "prescribed_release": "hydrology", "water_balance": "hydrology",
}

# Each facade owns its methods and helpers, independently of physical directories.
PROCESS_MODULES = {
    "surface_energy_radiation": ("surface_energy_surface_radiation_balance",),
    "surface_energy_evapotranspiration": ("surface_energy_penman_monteith",),
    "canopy_interception": ("canopy_storage_capacity",),
    "soil_water_balance": ("soil_single_layer",),
    "catchment_runoff_routing": ("catchment_linear_stores",),
    "river_channel_routing": ("river_muskingum_cunge", "river_local_inertial", "river_series",
                              "river_wind_stress", "river_prescribed_boundary",
                              "river_lateral_connections", "river_flow_acceptance"),
}

RIVER_METHODS = {
    "river_muskingum_cunge": "muskingum_cunge",
    "river_local_inertial": "inertial",
    "river_wind_stress": "inertial",
    "river_lateral_connections": "inertial",
    "river_flow_acceptance": "inertial",
}
RIVER_SHARED = frozenset({"river_series", "river_prescribed_boundary"})
RIVER_ENTRYPOINTS = frozenset({"river_muskingum_cunge", "river_local_inertial"})

PUBLIC_PROCESSES = frozenset(PROCESS_MODULES)

EXPECTED_PATHS = {
    "common": "common/", "types": "common/types/", "hydrology": "hydrology/", "io": "io/",
    "runner": "simulation/", "steps": "simulation/steps/",
}


@dataclass(frozen=True)
class Statement:
    text: str
    line: int


def statements(text: str) -> list[Statement]:
    result: list[Statement] = []
    current = ""
    start = 0
    for number, raw in enumerate(text.splitlines(), 1):
        code = code_part(raw).strip()
        if not code:
            continue
        if not current:
            start = number
        current = (current + " " + code.lstrip("&").strip()).strip()
        if current.endswith("&"):
            current = current[:-1].rstrip()
        else:
            result.extend(Statement(part.lower(), start) for part in split_top_level(current, ";"))
            current = ""
    if current:
        result.append(Statement(current.lower(), start))
    return result


def module_name(items: list[Statement]) -> str | None:
    for item in items:
        match = re.match(r"module\s+(?!procedure\b)([a-z_]\w*)", item.text)
        if match:
            return match.group(1)
    return None


def external_procedures(items: list[Statement]) -> list[Statement]:
    """Return procedure starts that are outside a module or program scope."""
    result: list[Statement] = []
    in_module = False
    in_program = False
    for item in items:
        if re.match(r"module\s+(?!procedure\b)[a-z_]\w*", item.text):
            in_module = True
            continue
        if re.match(r"program\s+[a-z_]\w*", item.text):
            in_program = True
            continue
        if re.match(r"end\s*module\b", item.text):
            in_module = False
            continue
        if re.match(r"end\s*program\b", item.text):
            in_program = False
            continue
        procedure = re.match(
            r"(?:(?:real(?:\([^)]*\)|\*\d+)?|integer|logical|character(?:\([^)]*\))?)\s+)?"
            r"(?:subroutine|function)\s+",
            item.text,
        )
        if procedure and not (in_module or in_program):
            result.append(item)
    return result


def edge_allowed(consumer: str, dependency: str, categories: dict[str, str],
                 processes: dict[str, str], public_processes=PUBLIC_PROCESSES) -> bool:
    if consumer in RIVER_SHARED and dependency in RIVER_METHODS:
        return False
    if consumer == "river_channel_routing" and dependency in RIVER_METHODS and dependency not in RIVER_ENTRYPOINTS:
        return False
    if consumer in RIVER_METHODS and dependency in RIVER_METHODS:
        if RIVER_METHODS[consumer] != RIVER_METHODS[dependency]:
            return False
    dependency_category = categories[dependency]
    if consumer == "application":
        return dependency_category == "types" or dependency in {
            "configuration_io", "log_io", "file_units", "runner", "initialization",
        }
    category = categories[consumer]
    if category == "common":
        return dependency_category == "common"
    if category == "types":
        return dependency_category == "types"
    if category == "hydrology":
        return dependency_category in {"types", "common"} or (
            dependency_category == "hydrology" and processes[consumer] == processes[dependency]
            and dependency not in public_processes
        )
    if category == "io":
        return dependency_category in {"types", "common"} or dependency in {"file_units", "series_io"} or (consumer == "hotstart_io" and dependency == "connection_io")
    if category in {"steps", "runner"} and dependency_category == "hydrology":
        return dependency in public_processes
    if category == "steps":
        return dependency_category in {"types", "common", "steps"}
    return category == "runner"


def declaration_parts(text: str) -> tuple[list[str], str] | None:
    """Recognize the declaration forms allowed by the policy, including legacy kinds."""
    match = re.match(r"(?:integer|real|logical|character|complex|double\s+precision|type|class|procedure)\b", text)
    if not match:
        return None
    kind = match.group()
    rest = text[match.end():].strip()
    if kind in {"type", "class", "procedure"} and not rest.startswith("("):
        return None  # Type definitions and SELECT TYPE guards are separate scopes.
    if rest.startswith("("):
        depth = 0
        quote = None
        index = 0
        while index < len(rest):
            character = rest[index]
            if quote:
                if character == quote:
                    if index + 1 < len(rest) and rest[index + 1] == quote:
                        index += 2
                        continue
                    quote = None
            elif character in "'\"":
                quote = character
            elif character == "(":
                depth += 1
            elif character == ")":
                depth -= 1
                if depth == 0:
                    rest = rest[index + 1:].strip()
                    break
            index += 1
        else:
            raise ValueError("unbalanced declaration type selector")
    elif rest.startswith("*"):
        selector = re.match(r"\*(?:\d+|\([^)]*\))", rest)
        if not selector:
            raise ValueError("unsupported legacy kind selector")
        rest = rest[selector.end():].strip()
    if "::" in rest:
        attributes, entities = rest.split("::", 1)
        attributes = split_top_level(attributes.lstrip(","))
    else:
        if rest.startswith(","):
            raise ValueError("declaration attributes require ::")
        attributes, entities = [], rest
    if kind == "procedure" and "pointer" not in attributes:
        return None  # A procedure declaration has no stored variable.
    return attributes, entities


def has_entity_initialization(entities: str) -> bool:
    """Find = or => outside array bounds, constructors and quoted literals."""
    depth = 0
    quote = None
    index = 0
    while index < len(entities):
        character = entities[index]
        if quote:
            if character == quote:
                if index + 1 < len(entities) and entities[index + 1] == quote:
                    index += 2
                    continue
                quote = None
        elif character in "'\"":
            quote = character
        elif character == "(":
            depth += 1
        elif character == ")":
            depth -= 1
        elif character == "=" and depth == 0:
            return True
        index += 1
    return False


def check_module_storage(relative: str, items: list[Statement]) -> list[str]:
    errors = []
    inside_type = False
    in_procedures = False
    interface_depth = 0
    for item in items:
        text = item.text
        if re.match(r"(?:abstract\s+)?interface\b", text):
            interface_depth += 1
        if re.match(r"end\s*interface\b", text):
            interface_depth -= 1
            continue
        if interface_depth:
            continue
        if re.match(r"type\s*(?:,.*?::\s*|::\s*|\s+)(?!is\b|default\b)\w+\s*$", text):
            inside_type = True
            continue
        if re.match(r"end\s*type\b", text):
            inside_type = False
            continue
        if inside_type:
            continue  # Component defaults do not give procedure-local instances SAVE.
        if text == "contains":
            in_procedures = True
            continue
        is_save = re.match(r"save\b(?:\s*(?:::)?\s*(?:[a-z_/]|$))", text)
        is_data = re.match(r"data\b\s*(?=[a-z_(])", text) and not has_entity_initialization(text[4:])
        if is_save or is_data:
            errors.append(f"{relative}:{item.line}: saved mutable state requires an explicit owner")
            continue
        if re.match(r"parameter\s*\(", text):
            errors.append(f"{relative}:{item.line}: separate PARAMETER statements are unsupported; use a parameter declaration")
            continue
        try:
            declaration = declaration_parts(text)
        except ValueError as error:
            errors.append(f"{relative}:{item.line}: {error}")
            continue
        if declaration is None:
            continue
        attributes, entities = declaration
        if "parameter" in attributes:
            continue
        if "save" in attributes:
            errors.append(f"{relative}:{item.line}: saved mutable state requires an explicit owner")
        elif not in_procedures:
            errors.append(f"{relative}:{item.line}: module-level mutable storage is forbidden")
        elif has_entity_initialization(entities):
            errors.append(f"{relative}:{item.line}: initialized procedure local has implicit saved state")
    return errors


def check_tree(source_root: Path, process_modules=None) -> list[str]:
    registry = PROCESS_MODULES if process_modules is None else process_modules
    owners = {}
    for facade, helpers in registry.items():
        for module in (facade, *helpers):
            if module in owners:
                raise ValueError(f"Module '{module}' has multiple process owners")
            owners[module] = facade
    files = sorted(source_root.rglob("*.f90"))
    parsed = {path: statements(path.read_text(encoding="utf-8")) for path in files}
    modules = {name: path for path, items in parsed.items() if (name := module_name(items))}
    categories = {}
    processes = {}
    for name, path in modules.items():
        parts = path.relative_to(source_root).parts
        if parts[:2] == ("common", "types"):
            categories[name] = "types"
        elif parts[:2] == ("simulation", "steps"):
            categories[name] = "steps"
        else:
            categories[name] = {"simulation": "runner"}.get(parts[0], parts[0])
        processes[name] = owners.get(name, name)
    edges: dict[str, set[str]] = {name: set() for name in modules}
    errors: list[str] = []
    programs: list[tuple[Path, Statement]] = []

    for path, items in parsed.items():
        relative = path.relative_to(source_root).as_posix()
        name = module_name(items)
        program_items = [item for item in items if re.match(r"program\s+\w+", item.text)]
        consumer = name if name else "application" if program_items else None
        programs.extend((path, item) for item in program_items)
        if name:
            if categories[name] == "hydrology" and name not in owners:
                errors.append(f"{relative}:1: hydrology module '{name}' requires an explicit process owner in PROCESS_MODULES")
            if categories[name] not in EXPECTED_PATHS:
                errors.append(f"{relative}:1: unclassified project module '{name}'")
                continue
            if name in CLASSIFICATION:
                prefix = EXPECTED_PATHS[CLASSIFICATION[name]]
                if not relative.startswith(prefix):
                    errors.append(f"{relative}:1: module '{name}' must be below src/{prefix}")
            errors.extend(check_module_storage(relative, items))
            if not any(item.text == "implicit none" for item in items):
                errors.append(f"{relative}:1: module '{name}' requires implicit none")
            if not any(item.text == "private" for item in items):
                errors.append(f"{relative}:1: module '{name}' requires default private visibility")
            if not any(re.match(r"public\s*::", item.text) for item in items):
                errors.append(f"{relative}:1: module '{name}' requires an explicit public API")
        elif not program_items and not external_procedures(items):
            errors.append(f"{relative}:1: source is not an approved project module or program")

        for item in external_procedures(items):
            errors.append(f"{relative}:{item.line}: external project procedure is forbidden")

        for item in items:
            match = re.match(r"use\s*(?:,\s*(intrinsic|non_intrinsic)\s*)?(?:::\s*)?([a-z_]\w*)(.*)", item.text)
            if not match:
                continue
            dependency, suffix = match.group(2), match.group(3)
            if dependency not in modules:
                continue
            if "only:" not in suffix:
                errors.append(f"{relative}:{item.line}: project import '{dependency}' requires an only list")
            if name:
                edges[name].add(dependency)
            if consumer and not edge_allowed(consumer, dependency, categories, processes, registry):
                errors.append(
                    f"{relative}:{item.line}: forbidden dependency {consumer} -> {dependency}"
                )

    visited: set[str] = set()
    active: set[str] = set()

    def visit(name: str) -> None:
        if name in active:
            errors.append(f"src:1: circular module dependency through '{name}'")
            return
        if name in visited:
            return
        visited.add(name)
        active.add(name)
        for dependency in sorted(edges[name]):
            visit(dependency)
        active.remove(name)

    for name in sorted(edges):
        visit(name)

    if len(programs) != 1:
        errors.append(f"src:1: expected exactly one program, found {len(programs)}")
    elif programs[0][0].relative_to(source_root).as_posix() != "simulation/main.f90":
        path, item = programs[0]
        errors.append(f"{path.relative_to(source_root)}:{item.line}: program must be simulation/main.f90")
    else:
        program_path, _ = programs[0]
        if not any(item.text == "implicit none" for item in parsed[program_path]):
            errors.append("simulation/main.f90:1: program requires implicit none")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--src", type=Path, default=ROOT / "src")
    args = parser.parse_args()
    errors = check_tree(args.src)
    if errors:
        print("\n".join(errors))
        return 1
    print(f"Fortran architecture check passed: {len(list(args.src.rglob('*.f90')))} files")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
