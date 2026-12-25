///|
fn assert_close(actual : Double, expected : Double, tol : Double) -> Unit raise {
  let diff = (actual - expected).abs()
  assert_true(
    diff <= tol,
    msg="expected \{expected} +/- \{tol}, got \{actual} (diff=\{diff})",
  )
}

///|
test "basic independent propagation and exact correlation cancellation" {
  let x = @uncertainties.ufloat(2.0, 0.1, tag="x").unwrap()
  let y = @uncertainties.ufloat(3.0, 0.2, tag="y").unwrap()
  let x2 = @uncertainties.ufloat(2.0, 0.1, tag="x2").unwrap()

  // Independent addition: std = sqrt(0.1^2 + 0.2^2)
  let s = x + y
  assert_close(s.nominal_value(), 5.0, 1.0e-15)
  assert_close(s.std_dev(), (0.01 + 0.04).sqrt(), 1.0e-15)

  // Distinct variables with same value do NOT cancel
  let diff_indep = x - x2
  assert_close(diff_indep.nominal_value(), 0.0, 1.0e-15)
  assert_close(diff_indep.std_dev(), 0.02.sqrt(), 1.0e-15)

  // Exact self-cancellation: x - x == 0 +/- 0, x / x == 1 +/- 0
  let zero = x - x
  assert_eq(zero.nominal_value(), 0.0)
  assert_eq(zero.std_dev(), 0.0)
  assert_eq(zero.derivatives().length(), 0)

  let one = x / x
  assert_eq(one.nominal_value(), 1.0)
  assert_eq(one.std_dev(), 0.0)
  assert_eq(one.derivatives().length(), 0)

  // Exact algebraic cancellation: (x + y) - x == y
  let back = x + y - x
  assert_close(back.nominal_value(), y.nominal_value(), 1.0e-15)
  assert_close(back.std_dev(), y.std_dev(), 1.0e-15)
  assert_close(@uncertainties.covariance(back, y), y.variance(), 1.0e-15)

  // 2*x vs x + x: identical standard deviation = 2 * std(x)
  let double_add = x + x
  let double_mul = x.mul_scalar(2.0)
  assert_close(double_add.std_dev(), 0.2, 1.0e-15)
  assert_close(double_mul.std_dev(), 0.2, 1.0e-15)
  assert_eq((double_add - double_mul).std_dev(), 0.0)
}

///|
test "product, quotient, scalar ops, and power rules" {
  let a = @uncertainties.ufloat(4.0, 0.2, tag="a").unwrap()
  let b = @uncertainties.ufloat(5.0, 0.5, tag="b").unwrap()

  let prod = a * b
  assert_close(prod.nominal_value(), 20.0, 1.0e-15)
  assert_close(prod.std_dev(), 5.0.sqrt(), 1.0e-14)

  let quot = a / b
  assert_close(quot.nominal_value(), 0.8, 1.0e-15)
  assert_close(quot.std_dev(), 0.008.sqrt(), 1.0e-14)

  // Product / b recovers exact a
  let rec_a = prod / b
  assert_close(rec_a.nominal_value(), 4.0, 1.0e-15)
  assert_close(rec_a.std_dev(), 0.2, 1.0e-14)
  assert_close((rec_a - a).std_dev(), 0.0, 1.0e-14)

  // Power rules: a^3 vs a*a*a
  let p3 = a.pow_const(3.0).unwrap()
  let aaa = a * a * a
  assert_close(p3.nominal_value(), 64.0, 1.0e-14)
  assert_close(p3.std_dev(), 48.0 * 0.2, 1.0e-13)
  assert_close((p3 - aaa).std_dev(), 0.0, 1.0e-13)

  // General x^y with uncertain exponent
  let xy = a.pow(b).unwrap()
  assert_close(xy.nominal_value(), 1024.0, 1.0e-12)
  let dx = 5.0 * 256.0
  let dy = 1024.0 * @math.ln(4.0)
  let expected_std = (dx * dx * 0.04 + dy * dy * 0.25).sqrt()
  assert_close(xy.std_dev(), expected_std, 1.0e-10)

  // Scalar operations
  assert_close(a.add_scalar(10.0).nominal_value(), 14.0, 1.0e-15)
  assert_close(a.sub_scalar(1.0).nominal_value(), 3.0, 1.0e-15)
  assert_close(a.rsub_scalar(10.0).nominal_value(), 6.0, 1.0e-15)
  assert_close(a.div_scalar(2.0).unwrap().std_dev(), 0.1, 1.0e-15)
  let inv_a = a.rdiv_scalar(1.0).unwrap()
  assert_close(inv_a.nominal_value(), 0.25, 1.0e-15)
  assert_close(inv_a.std_dev(), 0.2 / 16.0, 1.0e-15)
  assert_close((a * inv_a).std_dev(), 0.0, 1.0e-15)
}

///|
test "correlated_values and correlated_values_norm exact covariance recovery" {
  let noms = [1.0, 2.0, 3.0]
  let cov = [[0.04, 0.03, -0.01], [0.03, 0.09, 0.02], [-0.01, 0.02, 0.16]]
  let vars = @uncertainties.correlated_values(noms, cov).unwrap()
  assert_eq(vars.length(), 3)
  for i in 0..<3 {
    assert_close(vars[i].nominal_value(), noms[i], 1.0e-15)
  }
  let got_cov = @uncertainties.covariance_matrix(vars)
  for i in 0..<3 {
    for j in 0..<3 {
      assert_close(got_cov[i][j], cov[i][j], 1.0e-13)
    }
  }
  let total = vars[0] + vars[1] + vars[2]
  let expected_var = 0.04 + 0.09 + 0.16 + 2.0 * (0.03 - 0.01 + 0.02)
  assert_close(total.variance(), expected_var, 1.0e-13)

  // Rank-deficient PSD matrix (perfect correlation rho = +1.0)
  let corr_perfect = [[1.0, 1.0], [1.0, 1.0]]
  let pv = @uncertainties.correlated_values_norm(
    [(10.0, 0.5), (20.0, 0.5)],
    corr_perfect,
  ).unwrap()
  assert_close((pv[1] - pv[0]).nominal_value(), 10.0, 1.0e-15)
  assert_close((pv[1] - pv[0]).std_dev(), 0.0, 1.0e-13)
  assert_close((pv[1] + pv[0]).std_dev(), 1.0, 1.0e-13)

  // Partial negative correlation
  let corr_neg = [[1.0, -0.6], [-0.6, 1.0]]
  let nv = @uncertainties.correlated_values_norm(
    [(5.0, 0.4), (8.0, 0.5)],
    corr_neg,
  ).unwrap()
  let got_corr = @uncertainties.correlation_matrix(nv).unwrap()
  assert_close(got_corr[0][1], -0.6, 1.0e-13)
  assert_close(got_corr[1][0], -0.6, 1.0e-13)
}

///|
test "error_components, tag aggregation, z_score, and wrap_func" {
  let a1 = @uncertainties.ufloat(10.0, 0.3, tag="sensor").unwrap()
  let a2 = @uncertainties.ufloat(5.0, 0.4, tag="sensor").unwrap()
  let b = @uncertainties.ufloat(2.0, 0.5, tag="calibration").unwrap()
  let y = a1 + a2 + b.mul_scalar(2.0)

  assert_close(y.variance(), 1.25, 1.0e-14)
  let comps = y.error_components()
  assert_eq(comps.length(), 3)
  let mut sum_var = 0.0
  for c in comps {
    sum_var += c.variance_contribution
  }
  assert_close(sum_var, y.variance(), 1.0e-14)

  let by_tag = y.tag_error_components()
  assert_eq(by_tag.length(), 2)
  assert_eq(by_tag[0].label, "calibration")
  assert_close(by_tag[0].variance_share, 0.8, 1.0e-14)
  assert_eq(by_tag[1].label, "sensor")
  assert_close(by_tag[1].variance_share, 0.2, 1.0e-14)
  assert_close(by_tag[1].cumulative_share, 1.0, 1.0e-14)

  // std_score & z_score
  assert_close(
    y.std_score(y.nominal_value() + y.std_dev()).unwrap(),
    1.0,
    1.0e-14,
  )
  let m1 = @uncertainties.ufloat(9.80, 0.03).unwrap()
  let m2 = @uncertainties.ufloat(9.86, 0.04).unwrap()
  assert_close(@uncertainties.z_score(m1, m2).unwrap(), -1.2, 1.0e-13)

  // wrap_func vs exact analytical composition
  let x = @uncertainties.ufloat(1.5, 0.05, tag="x").unwrap()
  let w = @uncertainties.ufloat(0.8, 0.02, tag="w").unwrap()
  let wrapped = @uncertainties.wrap_func(
    fn(xs) { xs[0] * xs[0] * @math.sin(xs[1]) + @math.exp(xs[0] / xs[1]) },
    [x, w],
  ).unwrap()
  let exact_nom = 1.5 * 1.5 * @math.sin(0.8) + @math.exp(1.5 / 0.8)
  let df_dx = 2.0 * 1.5 * @math.sin(0.8) + @math.exp(1.5 / 0.8) / 0.8
  let df_dw = 1.5 * 1.5 * @math.cos(0.8) -
    @math.exp(1.5 / 0.8) * (1.5 / (0.8 * 0.8))
  let exact_std = (df_dx * df_dx * 0.0025 + df_dw * df_dw * 0.0004).sqrt()
  assert_close(wrapped.nominal_value(), exact_nom, 1.0e-14)
  assert_close(wrapped.std_dev(), exact_std, 1.0e-11)
  assert_close(wrapped.derivative_wrt_var(x).unwrap(), df_dx, 1.0e-10)
  assert_close(wrapped.derivative_wrt_var(w).unwrap(), df_dw, 1.0e-10)
}

///|
test "core error diagnostics for invalid inputs and non-PSD matrices" {
  let nan_val = 0.0 / 0.0
  assert_true(@uncertainties.ufloat(1.0, -0.1) is Err(NegativeStdDev(_)))
  assert_true(@uncertainties.ufloat(nan_val, 0.1) is Err(NonFiniteValue(_)))
  assert_true(
    @uncertainties.checked_div(
      @uncertainties.constant(1.0),
      @uncertainties.constant(0.0),
    )
    is Err(DivisionByZero(_)),
  )
  assert_true(
    @uncertainties.correlated_values([1.0, 2.0], [[1.0, 0.5], [0.2, 1.0]])
    is Err(AsymmetricMatrix(_, _, _)),
  )
  assert_true(
    @uncertainties.correlated_values([1.0, 2.0], [[1.0, 2.0], [2.0, 1.0]])
    is Err(NotPositiveSemiDefinite(_)),
  )
  assert_true(
    @uncertainties.correlated_values_norm([(1.0, 0.1), (2.0, 0.1)], [
      [1.0, 1.5],
      [1.5, 1.0],
    ])
    is Err(InvalidCorrelationMatrix(_)),
  )
  assert_true(@uncertainties.constant(1.0).std_score(2.0) is Err(ZeroStdDev(_)))
  let z0 = @uncertainties.ufloat(0.0, 0.1).unwrap()
  assert_true(z0.pow_const(0.5) is Err(DerivativeSingularity(_, _, _)))
  assert_true(
    @uncertainties.ufloat(-2.0, 0.1).unwrap().pow_const(0.5)
    is Err(DomainError(_, _)),
  )
}
