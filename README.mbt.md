# MoonBit Uncertainties Executable Public API Guide (`README.mbt.md`)

All code blocks below are executable MoonBit documentation tests (`mbt check`) compiled and run automatically by `moon test` across JavaScript (`js`), WebAssembly GC (`wasm-gc`), and Native (`native`).

## 1. Automatic Error Propagation & Exact Correlation Cancellation

```mbt check
///|
test "readme core propagation and exact correlation cancellation" {
  let v = @uncertainties.ufloat(12.0, 0.05, tag="voltmeter").unwrap()
  let r = @uncertainties.ufloat(4.0, 0.08, tag="ohmmeter").unwrap()
  let current = v / r

  // Exact self-cancellation invariants
  assert_eq((v - v).std_dev(), 0.0)
  assert_eq((v / v).std_dev(), 0.0)

  // Equivalent Ohm's law power formulas agree with exact zero difference
  let p_vr = v * v / r
  let p_vi = v * current
  let p_ir = current * current * r
  assert_true((p_vr - p_vi).std_dev() < 1.0e-14)
  assert_true((p_vr - p_ir).std_dev() < 1.0e-14)
}
```

## 2. Correlated Variables (`correlated_values` & `correlated_values_norm`)

```mbt check
///|
test "readme correlated_values and covariance recovery" {
  let cov_in = [[0.04, 0.03], [0.03, 0.09]]
  let vars = @uncertainties.correlated_values([1.0, 2.0], cov_in).unwrap()
  let cov_out = @uncertainties.covariance_matrix(vars)
  assert_true((cov_out[0][1] - 0.03).abs() < 1.0e-13)

  // Perfectly correlated pair (rho = +1): difference cancels exactly
  let perfect = @uncertainties.correlated_values_norm(
    [(10.0, 0.5), (20.0, 0.5)],
    [[1.0, 1.0], [1.0, 1.0]],
  ).unwrap()
  assert_true((perfect[1] - perfect[0]).std_dev() < 1.0e-13)
}
```

## 3. Complete `umath` Special Functions & Black-Box `wrap_func`

```mbt check
///|
test "readme umath identities, special functions, and wrap_func" {
  let theta = @uncertainties.ufloat(0.65, 0.02, tag="angle").unwrap()
  let s = @uncertainties.sin(theta)
  let c = @uncertainties.cos(theta)
  assert_true((s * s + c * c).std_dev() < 1.0e-14)

  // Special functions: erf + erfc == 1 +/- 0 and log(gamma(z)) == lgamma(z)
  assert_true(
    (@uncertainties.erf(theta) + @uncertainties.erfc(theta)).std_dev() < 1.0e-14,
  )
  let z = @uncertainties.ufloat(3.4, 0.05).unwrap()
  let g_diff = @uncertainties.log(@uncertainties.gamma(z).unwrap()).unwrap() -
    @uncertainties.lgamma(z).unwrap()
  assert_true(g_diff.std_dev() < 1.0e-13)

  // Lift arbitrary black-box function via 4th-order Richardson central differences
  let w = @uncertainties.wrap_unary(fn(x) { x * x * x + 2.0 * x }, theta).unwrap()
  let exact = theta.pow_const(3.0).unwrap() + theta.mul_scalar(2.0)
  assert_true((w - exact).std_dev() < 1.0e-10)
}
```

## 4. Scientific Notation Parsing (`ufloat_fromstr`) & PDG Formatting

```mbt check
///|
test "readme ufloat_fromstr and PDG formatting" {
  let u = @uncertainties.ufloat_fromstr("1.23(4)e-5").unwrap()
  assert_eq(@uncertainties.format_pm(u), "(1.23 +/- 0.04)e-5")
  assert_eq(@uncertainties.format_short(u), "1.23(4)e-5")
  assert_eq(@uncertainties.format_latex(u), "(1.23 \\pm 0.04) \\times 10^{-5}")
  assert_eq(@uncertainties.ufloat_fromstr("1.23").unwrap().std_dev(), 0.0)
}
```

## 5. Weighted Linear Regression, Audit Certificate & Pareto Error Budget SVG

```mbt check
///|
test "readme weighted linear fit, audit certificate, and Pareto SVG" {
  let xs = [10.0, 11.0, 12.0, 13.0, 14.0]
  let ys : Array[@uncertainties.UFloat] = []
  for x in xs {
    ys.push(@uncertainties.ufloat(2.0 + 3.0 * x, 0.1, tag="sensor").unwrap())
  }
  let fit = @uncertainties.linear_fit(xs, ys).unwrap()
  assert_true(fit.corr_slope_intercept < -0.99)

  // Correlated prediction achieves minimum uncertainty at x_bar = 12.0
  let pred = @uncertainties.predict_linear(fit, @uncertainties.constant(12.0))
  assert_true((pred.std_dev() - 0.1 / 5.0.sqrt()).abs() < 1.0e-13)

  let cert = @uncertainties.audit_uncertainties([fit.slope, fit.intercept, pred])
  assert_true(cert.certified)

  let svg = @uncertainties.render_error_budget_svg(
    "Linear Fit Prediction", pred,
  )
  assert_true(svg.has_prefix("<svg ") && svg.contains("CERTIFIED"))
}
```
