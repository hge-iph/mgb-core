# Upstream integration on the stacked river branch

The feature branch integrates `refactor/modularity` at
`23f1a395d2c2c97baab744d8af814a53dedfdffe` after feature commit
`1f4b6e39c05cd39d4c644126754fb5be69e71e0f`.

The two pull requests retain their stack:

- PR 26: `refactor/modularity` targets `fix/explicit-model-settings`.
- PR 28: `feature/river-extensions` targets `refactor/modularity`.

The integration uses a merge commit on the feature branch. The upstream branch
and both PR base branches remain unchanged. Both PRs remain open for their
separate review and merge decisions.

## Documentation reconciliation

Five files required content resolution: components and dependencies, execution
and data flow, the I/O reference, the process extension guide, and the testing
guide. The merged documentation retains upstream's implementation-level soil
and ET interfaces, method-registration example, prospective snow diagram,
state lifetimes, units, call sequence and extension-validation guidance.

Descriptions of the retired reservoir module, readers, release/cap procedures
and test registration are replaced by the feature branch's independent
hydraulic boundary and local assimilation interfaces. The merged descriptions
preserve the instantaneous observation gate, held correction, global response
controls, separate volume ledgers and restart companions. Observation sites
retain their land calculations. Existing outer-step discharge storage is
identified as retained legacy history rather than controller memory.

The inherited soil capillary-debit limitation and other upstream documentation
corrections remain intact. No Fortran source, CMake definition, test, script,
scientific default, fixture reference or tolerance changes in this merge.

## Validation

Validation on 7 December 2026 uses Ubuntu 26.04.1 LTS x64, GNU Fortran 13.3.0,
CMake 4.2.3 and the existing Release tree `build/gfortran`.

```bash
cmake --build build/gfortran -j 8
ctest --test-dir build/gfortran --output-on-failure
python -m mkdocs build --strict
python scripts/check_fortran_architecture.py
python scripts/check_fortran_format.py src tests/science
git diff --check
```

- The build requires no compilation because source and build files are unchanged.
- Seven of eight existing CTests pass, including Magdalena Muskingum.
- Magdalena inertial retains its known fixture mismatch: 230805 discharge,
  1886 level, 157799 total-water-storage and 53684 flooded-area values exceed
  the unchanged tolerances. The signature matches the pre-merge record.
- Strict MkDocs completes without missing-link or anchor notices. Architecture,
  Fortran layout and whitespace checks pass.

Disposable resolution tooling and logs are under `runs/upstream-merge-20261207/`.
Current-patch Intel and Windows validation remains pending, as recorded in the
feature validation notes. The distributed RS fixture and curated comparison
reports remain later PR work.
