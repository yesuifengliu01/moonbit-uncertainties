# Provenance & Upstream API Traceability (`SOURCES.md`)

This document records the provenance of all algorithms, API semantics, benchmark
scenarios, and offline verification references in `moonbit-uncertainties`
(`yesuifengliu/uncertainties`).

## 1. Upstream Reference Project

| Field | Detail |
| :--- | :--- |
| Upstream Project | `lmfit/uncertainties` (originally by Eric O. Lebigot) |
| Repository | https://github.com/lmfit/uncertainties |
| Reference Release | `3.2.3` (2025-04-21) |
| Upstream License | BSD-3-Clause (`LICENSE.txt`, preserved verbatim in `NOTICE`) |
| Port License | Apache-2.0 (verbatim OSI text in `LICENSE`, SHA-256 verified in CI) |
| Implementation Mode | Pure MoonBit 1.0 implementation (`moonbitlang/core` only, zero C FFI, zero Python runtime dependency) |

## 2. Upstream API & Module Mapping

| Upstream (`lmfit/uncertainties`) | `yesuifengliu/uncertainties` (MoonBit 1.0) | Notes |
| :--- | :--- | :--- |
| `ufloat(val, std, tag)` | `ufloat(nominal, std_dev, tag?)` / `constant(val)` | Unique `VarId` assignment, immutable affine map, `Err(NegativeStdDev)` on negative `std_dev` |
| `ufloat_fromstr(s, tag)` | `ufloat_fromstr(text, tag?, implicit_last_digit?)` | Supports `+/-`, `+-`, `±`, `(a+/-b)eN`, `1.23(4)`, `1.23(4)e-5`, `1.23(0.04)`, percentages `23 ± 13%`, Unicode `×10⁻⁵`; defaults plain `"1.23"` to `0.0` uncertainty (set `implicit_last_digit=true` for upstream 1-ULP convention) |
| `correlated_values(nom, cov)` | `correlated_values(nom_values, cov_matrix, tags?)` | Pure MoonBit Cyclic Jacobi symmetric eigendecomposition handling full-rank AND rank-deficient PSD covariance matrices |
| `correlated_values_norm(nom_stds, corr)` | `correlated_values_norm(nom_stds, corr_matrix, tags?)` | Validates unit diagonal, symmetry, and correlation bounds before delegating to `correlated_values` |
| `AffineScalarFunc` arithmetic | `Add`, `Sub`, `Mul`, `Div`, `Neg`, `pow`, `pow_const`, scalar ops | Exact cancellation `x - x == 0 ± 0`, `x / x == 1 ± 0` (overflow-safe `(dx - (x/y)*dy)/y`) |
| `wrap(f)` | `wrap_func`, `wrap_unary`, `wrap_binary`, `wrap_with_grad` | 4th-order Richardson-extrapolated central finite differences or user-supplied exact partial derivatives |
| `error_components()`, `derivatives`, `std_score()` | `error_components()`, `tag_error_components()`, `derivatives()`, `std_score()`, `z_score()` | Variance attribution per `VarId` and aggregated by `tag`; z-score compatibility test |
| `covariance_matrix()`, `correlation_matrix()` | `covariance_matrix(values)`, `correlation_matrix(values)` | Exact linear propagation $\Sigma_{ij} = \sum_v (\partial y_i/\partial v)(\partial y_j/\partial v)\sigma_v^2$ |
| `uncertainties.umath` | 30 `UFloat` functions (`sqrt`, `exp`, `expm1`, `log`, `log_base`, `log10`, `log2`, `log1p`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `sinh`, `cosh`, `tanh`, `asinh`, `acosh`, `atanh`, `hypot`, `hypot_n`, `fabs`, `degrees`, `radians`, `erf`, `erfc`, `gamma`, `lgamma`) + 5 scalar special functions (`erf_f64`, `erfc_f64`, `gamma_f64`, `lgamma_f64`, `digamma_f64`) | Analytical derivatives for all 30 `UFloat` functions (including exact digamma $\psi(x)$ for `gamma`/`lgamma`) + explicit domain/singularity `Result` diagnostics |
| `uncertainties.formatting` | `format_pm`, `format_pm_unicode`, `format_short`, `format_latex`, `format_ufloat`, `pdg_precision` | Full Particle Data Group (PDG) 354/949 significant-digit rule + explicit precision overrides |
| `uncertainties.unumpy` | `weighted_mean`, `gls_weighted_mean`, `linear_fit`, `predict_linear`, `uvec_*`, `umat_*`, `udet2`, `udet3` | Correlation-preserving weighted mean, WLS regression with analytical slope-intercept covariance, matrix/determinant propagation |
| Extensions original to `yesuifengliu/uncertainties` | `audit.mbt`, `svg.mbt`, `expr.mbt`, `js/`, `tools/uncertainties.cjs` | Independent `UncertaintyAuditCertificate`, Pareto error budget SVG, correlation heatmap SVG, expression evaluator, versioned Node CLI (`moonbit.uncertainties.v1`) |

## 3. Benchmarks & Example Specifications

All physics experiment benchmarks and JSON specs (`examples/pendulum.json`,
`examples/snell.json`, `examples/regression_corr.json`, plus built-in Ohm's law
and pendulum demonstrations in `cmd/`) are original synthetic textbook examples
authored for `moonbit-uncertainties` and licensed under Apache-2.0.

## 4. Offline Verification Tools (Not Bundled or Linked)

- `Python 3`, `NumPy` (BSD-3-Clause), and `SciPy` (BSD-3-Clause): used solely in
  offline `verification/verify_oracle.py` to independently compute $J \Sigma J^T$
  linear propagation, `scipy.special.{erf,erfc,gamma,gammaln,digamma}`, and
  eigendecomposition checks.
- Upstream `uncertainties` (BSD-3-Clause): optionally auto-detected in local runs
  and installed in GitHub Actions CI (`verification/verify_oracle.py`) for direct
  side-by-side numerical verification against `lmfit/uncertainties`. Zero Python
  code or binaries are shipped inside the MoonBit package archive.
