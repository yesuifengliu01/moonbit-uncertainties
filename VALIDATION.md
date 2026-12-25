# Verification & Validation Report (`VALIDATION.md`)

This document records the quantitative verification results, 3-backend numerical parity audit, packaging/consumer gates, performance measurements, and explicit non-goals for `moonbit-uncertainties` (`yesuifengliu/uncertainties@0.1.0`).

---

## 1. Toolchain & Automated Test Summary

| Gate | Command | Result |
| :--- | :--- | :--- |
| Compiler minimum (`>= 1.0.0-rc1`) | `python tools/check-moonc-version.py` | **PASS** (`moonc 1.0.0-rc1`) |
| Formatting | `moon fmt --check` | **PASS** (0 diffs) |
| Public interface snapshot | `moon info --target wasm-gc` | **PASS** (`pkg.generated.mbti` up to date) |
| Typecheck (all targets, zero warnings) | `moon check --target all --deny-warn` | **PASS** (0 warnings) |
| Unit + white-box + doc tests (`js`) | `moon test --target js --deny-warn` | **PASS** (32 / 32) |
| Unit + white-box + doc tests (`wasm-gc`) | `moon test --target wasm-gc --deny-warn` | **PASS** (32 / 32) |
| Unit + white-box + doc tests (`native`) | `moon test --target native --deny-warn` | **PASS** (32 / 32) |
| Release builds (`js`, `wasm-gc`, `native`) | `moon build --target <t> --release --deny-warn` | **PASS** (all 3 targets) |
| Mooncakes package + 9 adversarial mutants | `moon package --list` + `python tools/ci-package.py` | **PASS** (real archive + 9/9 mutants rejected) |
| Node CLI consumer contracts | `python tools/ci-consumers.py` | **PASS** (28 / 28 subprocess checks) |
| Standalone external public consumer | `python tools/ci-public-consumer.py` | **PASS** (JS, Wasm-GC, Native parity) |
| OSI Apache-2.0 `LICENSE` & `NOTICE` integrity | `tools/verify-package.py` & `verification/verify_oracle.py` | **PASS** (11,358B SHA-256 `cfc7749b...`) |

Test breakdown (**32 tests per backend**):
- `core_test.mbt` (5): basic propagation, exact self-cancellation (`x-x`, `x/x`, `(x+y)-x`), power rules, `correlated_values` / `correlated_values_norm` (full-rank & singular PSD), `error_components` / tags / `z_score` / `wrap_func`, invalid input diagnostics
- `umath_test.mbt` (4): 30 `umath` `UFloat` functions + 5 scalar special functions (`erf_f64`, `erfc_f64`, `gamma_f64`, `lgamma_f64`, `digamma_f64`) vs finite differences, trigonometric/logarithmic/special cancellation identities, reference precision, and domain/singularity errors
- `format_test.mbt` (3): `ufloat_fromstr` all formats, 15 malformed syntax rejections, PDG 354/949 rules & pm/short/unicode/latex round-trips
- `unumpy_audit_svg_test.mbt` (5): `weighted_mean` / `gls_weighted_mean`, WLS `linear_fit` slope–intercept covariance & bow-tie minimum, vector/matrix/`udet2`/`udet3`, `audit_with_oracle` / `compare_ufloats` / Pareto & heatmap SVGs, JSON expression spec runner
- `edge_cases_test.mbt` (7): extreme-magnitude `1e±200` overflow-free cancellation, Ohm's law 3-way equivalence, formatting carry/exponent edge cases, 6×6 SPD & rank-1 degenerate PSD matrices, `unumpy`/`expr` error boundaries, `wrap_with_grad`, correlated JSON groups
- `invariants_wbtest.mbt` (3): white-box Jacobi orthogonality ($V^T V = I$) & reconstruction ($V \Lambda V^T = A$), special-function branch smoothness (`erf@1.5`, `gamma@0.5`, `digamma@0.5,10.0`), canonical zero-derivative map pruning
- `README.mbt.md` (5): executable `mbt check` public API documentation tests

---

## 2. Independent Python + NumPy + SciPy Oracle Verification

Executed via `python verification/verify_oracle.py` (`Python 3.13.9`, `NumPy 2.5.1`, `SciPy 1.18.1`) against Release `cmd/audit_suite` builds:

| Verification Suite | Reference Oracle | Measured Max Error | Gate Tolerance | Status |
| :--- | :--- | :---: | :---: | :---: |
| Physics (Pendulum $g$, Ohm $P$, Ohm cancellation, Snell $n$) | Analytical + NumPy | **`2.220e-16`** | `< 1e-12` | **PASS** |
| 29 `umath` & `pow` oracle cases (nominals; full 30 `umath` + 5 scalar fns covered in unit tests) | `math` + `scipy.special.{erf,erfc,gamma,gammaln}` | **`2.979e-15`** (rel) | `< 1e-12` | **PASS** |
| 29 `umath` & `pow` oracle cases (`std_dev` / derivatives) | Analytical + `scipy.special.digamma` | **`5.274e-16`** (rel) | `< 1e-12` | **PASS** |
| Correlated 3×3 nonlinear vector `(f1, f2, f3)` nominals | NumPy + SciPy | **`0.000e+00`** | `< 1e-10` | **PASS** |
| Correlated 3×3 nonlinear covariance $J \Sigma J^T$ | Exact $J \Sigma J^T$ (cross-checked vs Richardson FD) | **`3.331e-16`** | `< 1e-10` | **PASS** |
| Correlated 3×3 nonlinear correlation matrix | Exact $J \Sigma J^T$ | **`2.220e-16`** | `< 1e-10` | **PASS** |
| Weighted Linear Regression (`slope`, `intercept`, `cov`, `corr`, `chi2`, `pred`) | Exact $(X^T W X)^{-1}$ normal equations | **`1.211e-12`** | `< 1e-11` | **PASS** |
| Correlated 3×3 matrix determinant `det3` | Analytical + Richardson FD Jacobian | **`4.441e-16`** | `< 1e-10` | **PASS** |
| **Upstream `lmfit/uncertainties` direct comparison** | Auto-enabled whenever Python `uncertainties` is installed (installed in `.github/workflows/ci.yml`) | Gated `< 1e-6` | `< 1e-6` | **CI-GATED** |

> **Note on `gamma` / `lgamma` derivative precision**: Upstream `lmfit/uncertainties` computes numerical finite-difference derivatives for `gamma`/`lgamma` (~`1e-8` precision), whereas `yesuifengliu/uncertainties` evaluates the exact analytical digamma function $\psi(x)$ to `~5e-16` relative precision against `scipy.special.digamma`.

---

## 3. Three-Backend Cross-Platform Parity & Performance

### Cross-Backend Drift (`verification/verify_oracle.py`)

Comparing every nominal value, standard deviation, covariance/correlation matrix entry, formatted string, and audit metric emitted by Release `cmd/audit_suite` across Node.js (`js`), `moonrun` (`wasm-gc`), and compiled native binary (`native`):

| Pair | Max Numerical Drift | Formatted String & Audit Parity |
| :--- | :---: | :---: |
| `js` vs `wasm-gc` vs `native` | **`2.220e-16`** (1 IEEE-754 ULP) | **100% byte-identical** |

### Release End-to-End Execution Latency (`tools/bench_perf.py`)

Running the full `cmd/audit_suite` (4 physics laws + 29 `umath`/`pow` oracle cases + 3×3 correlated nonlinear propagation + WLS regression + 3×3 `det3` + audit certificates + JSON output, median of 7 runs on Windows x64):

| Backend | Median Latency | Min | Max |
| :--- | :---: | :---: | :---: |
| **Native (`.exe`)** | **`16.01 ms`** | `14.49 ms` | `17.86 ms` |
| **Wasm-GC (`moonrun`)** | **`37.97 ms`** | `29.54 ms` | `43.56 ms` |
| **JavaScript (Node.js v24)** | **`79.09 ms`** | `68.12 ms` | `83.84 ms` |

---

## 4. Known Design Decisions & Explicit Non-Goals

1. **Plain string uncertainty default in `ufloat_fromstr`**: Following this library's specification, `ufloat_fromstr("1.23")` defaults to exact zero uncertainty (`1.23 +/- 0.0`). Callers desiring upstream `lmfit/uncertainties`'s implicit 1-ULP rule (`1.23 +/- 0.01`) can pass `implicit_last_digit=true` (or `--implicit` in `tools/uncertainties.cjs parse`).
2. **First-order linear Gaussian propagation scope**: Like `lmfit/uncertainties`, this library implements exact first-order linear error propagation ($J \Sigma J^T$), which is accurate when relative uncertainties are small enough that $f$ is locally linear over $\pm 1\sigma$.
3. **Explicit Non-Goals**:
   - Higher-order (second-order / Monte Carlo / polynomial chaos) nonlinear uncertainty propagation or asymmetric error bars (`+a / -b`)
   - Complex-valued `UComplex` numbers or full N-dimensional tensor broadcasting (`numpy.ndarray` ufuncs)
   - Arbitrary symbolic algebra simplification beyond first-order affine derivative tracking
   - Mutable post-hoc `std_dev` mutation on shared primitive variables (MoonBit `UFloat` values are intentionally immutable and self-contained for deterministic cross-backend concurrency)
