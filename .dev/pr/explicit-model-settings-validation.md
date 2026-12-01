# Model settings validation

Base: `3a20d8246ee9cc7b49e702388e1c282b668b0839` (`origin/main`).
Environment: Debian GNU/Linux 13.7 x64, CMake 3.31.6, Intel ifx 2026.2.0;
GNU Fortran 14.2.0 provides supplemental local coverage. GNU 13.3 and Windows
were unavailable. Fixtures: `regression-data-v1`, archive SHA-256
`def82c7c798642014e12de3aec472f079525164be8409dfdb6adfa13c3d41794`.

```bash
FC=/opt/intel/oneapi/compiler/2026.2/bin/ifx cmake -S . -B build/ifx -DCMAKE_BUILD_TYPE=Release
cmake --build build/ifx -j 4
ctest --test-dir build/ifx --output-on-failure
FC=gfortran cmake -S . -B build/gfortran -DCMAKE_BUILD_TYPE=Release
cmake --build build/gfortran -j 4
ctest --test-dir build/gfortran --output-on-failure
python3 -m unittest discover -s tests/architecture
python3 scripts/check_fortran_architecture.py
python3 scripts/check_fortran_format.py
python3 -m mkdocs build --strict
```

Both builds, the 11 synthetic settings tests (with Fortran bounds checking),
architecture checks, regression-harness tests, formatting, strict MkDocs, and
`git diff --check` pass. Both Magdalena model runs complete on both compilers;
both frozen-reference regression tests **fail**. References and tolerances
remain unchanged. Current main reproduces all seven reference outputs exactly
with ifx. The following ifx changes therefore apply against both main and the
frozen references; each output contains 601,812 samples.

Relative L1 means `sum(abs(new-main)) / sum(abs(main))` over the full output.

| Output | Maximum absolute change | Relative L1 change |
| --- | --- | --- |
| Inertial discharge | 2073.6123 m³/s | 13.16999% |
| Inertial total water storage | 2271.1614 mm | 14.02486% |
| Inertial level | 2.0691214 m | 0.037870% |
| Inertial flooded area | 903.98422 km² | 15.37192% |
| Muskingum discharge | 2017.4189 m³/s | 13.84695% |
| Muskingum total water storage | 135.70477 mm | 8.37403% |
| Muskingum runoff | 85.823273 mm | 13.14515% |

Frozen comparisons use unchanged `atol=1`, `rtol=0.1`. Outside-tolerance sample
counts are 579,952 / 601,359 / 12,352 / 75,329 for the inertial outputs above
and 570,447 / 597,784 / 456,099 for Muskingum. GNU has the same reported maxima
and failure counts; its outputs are not universally byte-identical to ifx.

Isolated changes against main attribute the discharge changes as follows:

| Change | Inertial max / relative L1 | Muskingum max / relative L1 |
| --- | --- | --- |
| Remove resistance ×1.5 | 2270.7515 m³/s / 14.04240% | 2017.4189 m³/s / 13.84695% |
| Honor supplied Kinf | 412.84180 m³/s / 1.10389% | 0 / 0% |
| Expose defaults only; remove WC cap; correct daily canopy capacity (separate runs) | Byte-identical for all compared outputs | Byte-identical for all compared outputs |

The isolated inertial maximum total-water-storage changes are 1335.3999 mm
for resistance and 1165.3655 mm for infiltration; the combined response is
nonlinear.

The fixture has 66 active subbasin/soil-HRU parameter slots across 1,970
catchment HRUs: all use WC=0.1 and Kinf=0. Active Kint values are 2, 5, 10,
20, and 30 mm/day. Honoring Kinf therefore disables the former derived
infiltration. Daily canopy capacity is unchanged; synthetic hourly/daily
tests verify the correction and test WC above the former cap.

An existing conservation defect remains: river continuity clamps negative
volume to zero without limiting the soil's requested infiltration to available
river water. A closed, one-step synthetic case with Kinf=50 mm/day, 50% soil
saturation, and 0.5 km² flooded area credits 12,500 m³ to soil. A river with
500,000 m³ loses exactly 12,500 m³ (covered by the coupled test); a river with
100 m³ ends at zero, leaving 12,400 m³ unsupported exchange. This settings
change preserves the exchange equations and does not solve that defect.
