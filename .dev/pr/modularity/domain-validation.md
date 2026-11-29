# Domain restructuring validation

Baseline: `e567456`, same-compiler Release executables on Linux x64. All seven CTest cases passed with GNU Fortran 14.2 and Intel ifx 2026.2. Windows and GNU 13.3 were not exercised locally.

The two Magdalena fixtures produce seven binary files, each containing 601,812 real32 values. All GNU outputs match byte for byte. Intel Muskingum outputs, inertial flooded area and inertial level match byte for byte. Intel inertial discharge differs at 91 values and total water storage at two. The largest absolute differences are 0.000030517578125 m³/s and 0.000030517578125 mm respectively. The differences pass existing fixture tolerances. These comparisons establish output agreement at the stated precision; their compiler-level cause has not been isolated.

The [timing samples](domain-runtime.json) are five alternating paired measurements following warmup, with the same inputs and output selection. Intel median elapsed time in seconds was 4.110 → 4.028 for inertial and 0.683 → 0.605 for Muskingum. These short basin runs do not establish a general speedup.

The coupled-interval contract exercises history advancement independently of discharge output. The soil contract checks the accepted floodplain infiltration with coupling enabled and disabled. The architecture suite checks that coupling can only call public scientific processes. Existing restart layouts and their documented omissions remain in effect.
