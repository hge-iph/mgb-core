# Coding conventions

English is the working language for new source identifiers, comments,
documentation, build messages, and developer tooling. Source formatting is
checked in `src` and `tests/science` with fprettify 0.3.7 using the committed `.fprettify.rc` settings and
the pinned dependency in `requirements-dev.txt`.

## Language and naming

- Modules, routines, variables, and source files use descriptive
  `lower_snake_case` names.
- State and data names are nouns; routine names use leading verbs.
- Domain types under `src/common/types` own parameters, state, forcing, and exchanges.
  The application creates instances and passes explicit arguments to consumers.
- Public collection sizes carry `_count`, and general lookup indices carry `_index`.
  Equation kernels use role-qualified local indices such as `i_catch`,
  `i_hru`, `i_sub`, `i_step`, `i_reach`, and `i_face`.
- Fortran file-unit constants carry `_unit`.
- Conventional scientific terms such as `q`, `v`, `et`, `dt`, `hru`, `x`, and
  `y` remain valid components of descriptive names.
- Physical units appear in declaration or interface comments, not in names;
  `_unit` remains reserved for Fortran file-unit constants.

Scientific equation kernels may use compact lowercase notation when it makes
an established equation recognizable. Aligned trailing comments on declarations
and associations record the meaning and units of each compact symbol. Compact names
remain local variables, dummy arguments, or routine-local component associations.
For example, a soil-water kernel may use `p`, `w`,
`wm`, `b`, `lambda`, `k_int`, `d_sup`, and `dt`, while persistent arrays retain
descriptive names such as `precipitation` and `soil_water_storage`.

Local associations use short domain names such as `n_catch`, `a_catch`,
`q_in`, `q_out`, and `v_bas`. The selector retains the full component name,
and the adjacent comment describes the quantity and units. Qualifiers such
as `_prev`, `_in`, and `_all` distinguish time levels, scalar inputs, and
whole-array associations when working variables use the same scientific
symbol. I/O aliases use short role names such as `in_dir` and `save_q`.

Semantic qualifiers such as `_prev`, `_curr`, `_in`, `_out`, `_up`, and
`_down` identify state relationships; numbered state names are not used. Each
symbol retains one physical quantity. Persistent state uses descriptive names
such as `catchment_q_current` and `inertial_q`.

## Comments and runtime names

Comments explain intent, units, assumptions, file layouts, and non-obvious
hydrological or numerical behavior. They describe the reason for a statement
rather than restating it. Version control carries edit history; dated
modification banners, author initials, manual call inventories, and disabled
debug prints are absent from source comments.

Published titles and proper names retain their original language. A Portuguese
domain term with no unambiguous direct translation is retained and explained
in the surrounding documentation.

The current runtime interface uses the namelist groups and keys documented in
the [I/O reference](../architecture/io-reference.md), together with the
established input filenames listed there. Historical names are not accepted as
aliases. Binary layouts, numerical values, units, and execution order remain
stable.

## Fortran style

- Indentation uses four spaces, and tabs are forbidden.
- Source lines, including OpenMP directives, are at or below 132 columns.
- Fortran keywords, intrinsics, identifiers, operators, and logical constants
  use lowercase.
- Prose comments, user-facing strings, publication titles, and proper names
  retain their case.
- Spaces surround commas and assignment, relational, logical, and additive
  operators. Multiplication, division, and exponentiation remain compact.
- Declarations use explicit double-colon syntax, with one variable per line.
- Each `allocate` or `deallocate` statement has one target.
- Behavioral, common, I/O, and runner modules have default `private`
  visibility and list their public API. Type modules expose definitions and
  allocation procedures; instances belong to the application.
- Every project-module import has an `only` list with one imported name per
  line.
- Project procedure definitions have one dummy argument per line. Project
  subroutine calls have one actual argument per line; intrinsic calls and
  project mathematical function references remain inline.
- Nested blocks use four-space indentation.
- Routine-entry `associate` blocks expose the derived-type components used by
  the executable body. Each association occupies one continuation line, and
  consecutive associations are grouped by owning object. Equation kernels use
  documented scientific symbols; coordination and I/O use short domain and
  role names. Meanings and units remain beside the corresponding declaration
  or association.
- Every continuation line begins with `&` and is indented four spaces beyond
  the statement it continues.
- Non-procedure lists break at commas; continuation indentation follows the
  statement structure.
- Mathematical equations that fit within 132 columns occupy one physical line.
  Longer expressions break at complete additive terms, factors, or argument
  groups. Powers stay with their base expressions. Continuations preserve
  operation order, parentheses, and kinds.
- Long format-control literals may retain their continuation marker at the
  statement indentation when required by the line-length limit.
- Kinds, interfaces, relational syntax, calculations, and declaration
  semantics remain unchanged when formatting is the only change.

Component associations begin after the routine's declarations. Array
associations select whole arrays; their subscripts remain inside loops.
Allocation and deallocation targets retain their component names. Components
that are unallocated on entry or whose storage changes during the routine
retain direct access within the branch where their storage is valid.
Scalar-only routines, allocation-only routines, and wrappers that forward
whole objects retain their existing executable structure.

Working variables retain explicit assignments when they carry a numeric
conversion, a snapshot, or a value that evolves during the calculation.
Associations preserve the selected component's kind and refer to its current
value. Their scopes preserve the existing OpenMP sharing and private-variable
behavior.

The land-step and linear-store calculations retain qualified timestep
references. Paired Intel `ifx` checks establish byte-identical outputs with
these references; component associations for these timesteps alter output
rounding.

Named intermediate quantities expose physical terms and numerical factors in
complex equations. Their declarations retain the kind of the original
subexpression, and their assignments retain its operations and parentheses.
Readability changes preserve same-compiler binary outputs byte for byte;
paired runs use identical inputs, output flags, compiler options, and thread
counts. Intermediate extractions that alter those outputs are revised or
removed.

Numeric `format` labels retain their required source syntax. Generated
documentation, namelist values, and runtime strings use their own formatting.
The formatter preserves relational operators because the source's established
relational syntax remains part of the behavior-preserving style migration.

## Policy checks

The repository-root reference commands are:

```bash
python -m pip install -r requirements-dev.txt
python scripts/check_fortran_format.py
python scripts/check_fortran_architecture.py
git diff --check
```

The format checker runs fprettify on a temporary copy, then validates
indentation, continuation markers, line lengths, equations, associations, declarations,
allocation targets, imports, procedure definitions, and project subroutine
calls. CI runs the same policy checks.

The architecture checker recognizes intrinsic, derived-type, polymorphic and
procedure-pointer declarations. Procedure-local value or pointer initialization,
`SAVE`, and `DATA` require explicit run-owned storage. Derived-type component
defaults and named constants retain their normal declaration semantics.
Separate legacy `PARAMETER(...)` statements are unsupported by this policy;
constants use a declaration with the `parameter` attribute.

## Scientific modules

Hydrology directories name physical domains. Public files name processes and
method files name formulations. Module names join the domain and file stem:
`soil/water_balance.f90` declares `soil_water_balance`.
A public process with one fixed implementation can re-export its method.
Coordinators import public processes. Methods receive explicit physical inputs.

Functions return one coherent result, including an accepted storage and its
compatible fluxes. Prefer pure functions for calculations. Subroutines prepare
reusable data, update owned state or large arrays, perform I/O, or advance an
interval. Use `compute` and `solve` for calculations, `initialize` for initial
values, `prepare` for coefficients and tables, and `advance` for coordination.
