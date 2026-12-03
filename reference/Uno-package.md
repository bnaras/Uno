# Uno: R interface to the Uno nonlinear optimization solver

R bindings to [Uno](https://github.com/cvanaret/Uno) (Unifying Nonlinear
Optimization), a C++ solver for nonlinearly constrained optimization,
via Uno's C API. The HiGHS QP/LP subproblem solver used by the SQP
presets is reached at run time through the highs package, and the MUMPS
linear solver used by the interior-point preset through the rmumps
package (both bound when the namespace loads; see
[`uno_mumps_version`](https://bnaras.github.io/Uno/reference/uno_mumps_version.md)).
Intended as a nonlinear (DNLP) backend for CVXR; this is the R analog of
the `unopy` Python package.

## See also

[`uno_solve`](https://bnaras.github.io/Uno/reference/uno_solve.md) to
solve a nonlinear program,
[`uno_version`](https://bnaras.github.io/Uno/reference/uno_version.md)
for the linked Uno version,
[`uno_options`](https://bnaras.github.io/Uno/reference/uno_options.md)
and
[`uno_status_labels`](https://bnaras.github.io/Uno/reference/uno_status_labels.md)
for what the linked Uno accepts and returns.

## Author

**Maintainer**: Balasubramanian Narasimhan <naras@stanford.edu> (R
package: R/, src/uno_binding.cpp, src/dmumps_shim.c, build scripts)
\[copyright holder\]

Authors:

- Balasubramanian Narasimhan <naras@stanford.edu> (R package: R/,
  src/uno_binding.cpp, src/dmumps_shim.c, build scripts) \[copyright
  holder\]

- Charlie Vanaret (Bundled Uno C++ solver (inst/uno, MIT); designed and
  implemented Uno) \[copyright holder\]

- Alexis Montoison (Uno interfaces, including the C API
  (inst/uno/interfaces/C) the R binding calls; MA86 interface; KKT
  system dumper) \[copyright holder\]

Other contributors:

- Sven Leyffer (Co-developed the Uno unification framework (Vanaret and
  Leyffer 2026)) \[contributor\]

- Oscar Dowson (Uno contributor) \[contributor\]

- Joris Gillis (Uno dynamic loader
  (inst/uno/uno/tools/DynamicLoader.\*)) \[contributor, copyright
  holder\]

- Alasdair Gray (Uno contributor) \[contributor\]

- Ping He (Uno contributor) \[contributor\]

- Marcel Jacobse (Uno contributor) \[contributor\]

- Arnav Kapoor (Uno contributor) \[contributor\]

- David Kiessling (Uno funnel globalization method
  (inst/uno/uno/ingredients/glob/switching/funnel_methods))
  \[contributor, copyright holder\]

- Rujia Liu (Uno contributor) \[contributor\]

- Stefano Lovato (Uno C API, logger stream, options and status
  reporting) \[contributor\]

- Manuel Schaich (Uno MA27 interface
  (inst/uno/uno/ingredients/subproblem_solvers/MA27); not compiled in
  this package) \[contributor, copyright holder\]

- Silvio Traversaro (Uno contributor) \[contributor\]
