# MoonBit Uncertainties (`yesuifengliu/uncertainties`)

A faithful, zero-dependency pure MoonBit 1.0 port of [`lmfit/uncertainties`](https://github.com/lmfit/uncertainties) (originally authored by Eric O. Lebigot, BSD-3-Clause) for **automatic first-order linear error propagation, exact correlation tracking, `umath` special functions, `unumpy` regression & matrix propagation, PDG scientific formatting, and auditable error budgets**.

- **Targets**: JavaScript (`js`), WebAssembly GC (`wasm-gc`, preferred), and Native (`native`)
- **Compiler**: `moonc >= 1.0.0-rc1` (modern `moon.mod` + `moon.pkg` DSL)
- **Runtime Dependencies**: **Zero** third-party dependencies (`moonbitlang/core` only), zero C FFI
- **License**: Apache-2.0 (verbatim OSI text in [`LICENSE`](LICENSE); upstream BSD-3-Clause attribution in [`NOTICE`](NOTICE) and [`SOURCES.md`](SOURCES.md))

---

## Core Capabilities

1. **Affine Linear Expansion & Correlation Tracking (`types.mbt`, `core.mbt`, `ops.mbt`)**
   - Unique deterministic `VarId` and optional `tag` per independent measurement; immutable partial-derivative maps preserve all correlations across arbitrary expressions.
   - Exact correlation cancellation: `(x - x).std_dev() == 0.0`, `(x / x).std_dev() == 0.0` (using overflow-safe `(dx - (x/y)*dy)/y` even at `1e±200`), and `((a + b) - a) == b`.
   - `correlated_values(nom_values, cov_matrix)` & `correlated_values_norm(nom_stds, corr_matrix)` using **scale-invariant $D R D$ Cyclic Jacobi symmetric eigendecomposition** — accurately handles both full-rank SPD and rank-deficient PSD covariance matrices (e.g. $\rho = \pm 1$ or mixed zero-variance variables).
   - Full arithmetic (`+`, `-`, `*`, `/`, `-x`, `pow`, `pow_const`, scalar mixed ops) and generic black-box function lifting (`wrap_func`, `wrap_unary`, `wrap_binary`, `wrap_with_grad`) via 4th-order Richardson-extrapolated central finite differences.
   - Statistical diagnostics: `nominal_value`, `std_dev`, `variance`, `derivatives`, `error_components`, `tag_error_components`, `covariance`, `covariance_matrix`, `correlation_matrix`, `std_score`, `z_score`.

2. **Complete `umath` Library with Pure MoonBit Special Functions (`umath.mbt`)**
   - **30 `UFloat` mathematical functions** with exact analytical derivatives (`sqrt`, `exp`, `expm1`, `log`, `log_base`, `log10`, `log2`, `log1p`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `sinh`, `cosh`, `tanh`, `asinh`, `acosh`, `atanh`, `hypot`, `hypot_n`, `fabs`, `degrees`, `radians`, `erf`, `erfc`, `gamma`, `lgamma`) plus **5 pure MoonBit scalar special functions** (`erf_f64`, `erfc_f64`, `gamma_f64`, `lgamma_f64`, `digamma_f64`).
   - Pure MoonBit IEEE-754 double-precision implementations of `erf`/`erfc` (positive series + Modified Lentz continued fraction), `gamma`/`lgamma` (Lanczos $g=7, N=9$ + Euler reflection), and exact analytical `digamma` ($\psi(x) = \Gamma'(x)/\Gamma(x)$) matching `scipy.special` to $\le 2.98 \times 10^{-15}$.
   - Explicit `Result[UFloat, UncertaintyError]` diagnostics on domain violations (`log(<=0)`, `sqrt(<0)`, `gamma` poles) and derivative singularities (`sqrt(0)`, `asin(±1)`, `acosh(1)`, `hypot(0,0)`).

3. **Scientific Notation Parser & PDG Formatting (`format.mbt`)**
   - `ufloat_fromstr`: parses `"1.23+/-0.04"`, `"1.23 ± 0.04"`, `"(1.23+/-0.04)e-5"`, `"(1.23 ± 0.04) × 10⁻⁵"`, `"1.23(4)"`, `"1.23(4)e-5"`, `"-0.00123(45)"`, `"72.1(2.2)"`, `"38.5 +- 10%"`, `"2.0e5 (±5%)"`, and plain `"1.23"` (default zero uncertainty; pass `implicit_last_digit=true` for upstream 1-ULP rule), with strict syntax rejection.
   - Particle Data Group (PDG) 354/949 rounding (`pdg_precision`) across `format_pm`, `format_pm_unicode`, `format_short`, `format_latex`, and `format_ufloat`, with optional `sig_digits` and `scientific` overrides.

4. **`unumpy` Regression/Matrix Propagation, Audit Certificates & SVG Charts (`unumpy.mbt`, `audit.mbt`, `svg.mbt`, `expr.mbt`)**
   - Correlation-preserving `weighted_mean`, Generalized Least Squares `gls_weighted_mean`, WLS/OLS `linear_fit` + `predict_linear` (preserving exact slope–intercept covariance), vector/matrix ops (`uvec_dot`, `uvec_norm`, `umat_vec_mul`, `umat_mul`, `udet2`, `udet3`).
   - Independent `UncertaintyAuditCertificate` verifying variance additivity, covariance symmetry & PSD eigenvalues, Cauchy-Schwarz $|\rho_{ij}| \le 1$, cancellation invariants, and optional finite-difference Jacobian cross-checks, plus `compare_ufloats` CI regression diffs.
   - Pure MoonBit standalone Pareto error-budget SVG (`render_error_budget_svg`) and correlation-matrix heatmap SVG (`render_correlation_matrix_svg`), plus a recursive-descent expression evaluator (`eval_expression`, `eval_problem_json`).

---

## Installation

```bash
moon add yesuifengliu/uncertainties@0.1.0
```

Add `"yesuifengliu/uncertainties"` to your `moon.pkg` imports. See [`README.mbt.md`](README.mbt.md) for executable `mbt check` API examples and [`examples/public_consumer/`](examples/public_consumer/) for a standalone consumer project.

---

## Quickstart & Runnable Examples

### 1. Run Pure MoonBit Demos Across Backends

```bash
# Classic physics experiments (Pendulum g, Ohm's law cancellation, Snell's law, WLS fit)
moon run cmd/main --target wasm-gc

# Full 29-case umath/pow oracle + 3x3 correlated + WLS + det3 + audit certificate JSON suite
moon run cmd/audit_suite --target js

# Generate standalone Pareto error budget SVG
moon run cmd/render_svg --target wasm-gc > error_budget.svg
```

Expected excerpt from `moon run cmd/main --target wasm-gc`:

```text
[1] Simple Pendulum Gravity Determination: g = 4*pi^2*L / T^2
    L = 1.0000 ± 0.0020 m
    T = 2.006 ± 0.005 s
    g = 9.81 ± 0.05 m/s^2  [short: 9.81(5) | LaTeX: 9.81 \pm 0.05]
      - stopwatch: 86.1% of variance (delta = +/- 0.04890654133632717)
      - meter_stick: 13.9% of variance (delta = +/- 0.01962130438413446)

[2] Ohm's Law Power & Exact Correlation Cancellation
    P(V^2/R) = 36.0 +/- 0.8 W
    P(V*I)   = 36.0 +/- 0.8 W
    P(I^2*R) = 36.0 +/- 0.8 W
    Exact cancellation check: std(P_vr - P_vi) = 0, std(P_vr - P_ir) = 0
```

### 2. Zero-Dependency Node.js CLI (`tools/uncertainties.cjs`)

First build the JS CJS bundle (`moon build --target js --release`), then invoke:

```bash
node tools/uncertainties.cjs --help
node tools/uncertainties.cjs parse "1.23(4)e-5"
node tools/uncertainties.cjs format 1.23e-5 4e-7
node tools/uncertainties.cjs eval examples/pendulum.json
node tools/uncertainties.cjs budget examples/pendulum.json g_corrected
node tools/uncertainties.cjs audit examples/regression_corr.json
node tools/uncertainties.cjs diff examples/snell.json examples/snell.json 1e-12 1e-12
node tools/uncertainties.cjs svg --exclusive --expr g_corrected examples/pendulum.json pendulum_budget.svg
```

All JSON outputs carry `"schema": "moonbit.uncertainties.v1"`, enforce strict UTF-8 (accepting a single leading BOM), support `--stdin` and `--out <file> [--exclusive]` atomic writes, and use deterministic exit codes (`0` pass/certified, `2` I/O/UTF-8/syntax/domain error, `3` audit or regression tolerance failure).

---

## Reproducible Verification Suite

```bash
python3 tools/check-moonc-version.py
moon fmt --check
moon info --target wasm-gc
moon check --target all --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn
moon build --target js --release --deny-warn
moon build --target wasm-gc --release --deny-warn
moon build --target native --release --deny-warn
moon package --list
python3 tools/ci-package.py
python3 tools/ci-consumers.py
python3 tools/ci-public-consumer.py
python3 verification/verify_oracle.py
```

See [`VALIDATION.md`](VALIDATION.md) for the complete NumPy/SciPy oracle error tables, 3-backend drift audit (`2.22e-16`), release latency benchmarks, and explicit scope boundaries.

---

## License & Attribution

Licensed under **Apache-2.0** ([`LICENSE`](LICENSE)). Ported with full attribution from `lmfit/uncertainties` (BSD-3-Clause, Copyright (c) 2010–2020 Eric O. LEBIGOT); see [`NOTICE`](NOTICE) and [`SOURCES.md`](SOURCES.md).
