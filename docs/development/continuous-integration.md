# Automation and documentation

Pull requests and pushes are checked by GitHub Actions. The workflows use the
same build, test, formatting, and documentation commands described in this
site.

## Documentation workflow

The documentation workflow runs when pull requests open, reopen, or receive
new commits, and on pushes to its configured branches. It uses Python 3.12,
installs `requirements-docs.txt`, and runs `python -m mkdocs build --strict`.
Successful push builds, including pushes to `main`, upload the generated
`site/` directory and deploy it to GitHub Pages. The branch filters are defined
in `.github/workflows/docs.yml`.

Each pull-request revision also includes a `documentation-preview` artifact
containing the rendered site. Its pages use `.html` links, so the extracted
`index.html` opens directly in a browser. Diagram rendering and mathematical
typesetting load their existing CDN dependencies. The preview build uses:

```bash
python -m mkdocs build --strict --no-directory-urls --site-dir build/docs-preview
```

## Fortran format and architecture workflow

The format workflow runs when pull requests open or reopen and on manual
dispatch. Its pull-request event list is `opened, reopened`; subsequent commits
and pushes do not trigger this workflow. It installs the pinned development
tools, checks Fortran formatting, checks the module architecture, and runs the
focused architecture-checker unit tests.

## GNU Fortran regression workflow

The regression workflow runs when pull requests open, reopen, or receive new
commits, on pushes to `main`, and on demand. On Ubuntu 24.04 it installs GNU
Fortran 13 and downloads the pinned fixture release into an empty cache
specific to the workflow run and attempt. Archive and per-file hashes are
verified before the build and model execution.

The workflow configures `build/gfortran`, builds the executable, and runs the
complete eight-test CTest suite: three inherited process/coordinator contract
executables, model-settings checks, architecture, regression-harness unit tests,
and both Magdalena routing regressions. The
[registered validation coverage](testing.md#registered-validation-coverage)
focuses on architecture enforcement and regression checks while retaining
upstream process, river-coupling and output-independence coverage.
The model runs use the verified downloaded
archive. Public fixture downloads permit fork pull requests to use the same
path without repository secrets. Failed runs upload the CTest logs and
preserved runtime directories as artifacts.

The [testing guide](testing.md) describes the Magdalena fixtures and the
[build guide](build.md) records validated compiler environments. Workflow
definitions remain under `.github/workflows/`.

## Documentation maintenance

The MkDocs site is built from `docs/` with the configuration in `mkdocs.yml`.
Documentation dependencies are pinned in `requirements-docs.txt`.

Install the dependencies and start the development server with:

```bash
python3 -m pip install -r requirements-docs.txt
python3 -m mkdocs serve
```

Build the strict site used by pull-request validation with:

```bash
python3 -m mkdocs build --strict
```

The generated site is written to `site/` and is not committed.

## Documentation boundaries

Technical explanations belong in `docs/`: architecture, scientific domains,
execution and data flow, shared state, I/O contracts, formulation, and durable
design decisions. Contributor workflow instructions remain in
`CONTRIBUTING.md`, which links to the canonical technical pages.

Model pages explain scientific concepts, equations, processes, parameters,
and assumptions. Architecture pages explain source structure, module
interfaces, state organization, execution flow, and runtime file ownership.
Development pages explain environments, builds, testing, debugging,
automation, documentation maintenance, and coding standards.

Documentation uses declarative, active prose with concrete technical terms.
Headings and lists state facts, responsibilities, or behavior. Explanations
record intent, assumptions, units, file formats, and non-obvious hydrological
behavior.
