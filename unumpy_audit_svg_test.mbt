///|
fn assert_approx(
  actual : Double,
  expected : Double,
  tol : Double,
) -> Unit raise {
  let diff = (actual - expected).abs()
  assert_true(
    diff <= tol,
    msg="expected \{expected} +/- \{tol}, got \{actual} (diff=\{diff})",
  )
}

///|
test "unumpy weighted_mean and gls_weighted_mean with shared systematic correlation" {
  // Independent weighted mean: x1 = 10.0 +/- 0.2, x2 = 10.4 +/- 0.4
  // w1 = 25, w2 = 6.25, sum_w = 31.25
  // mean = (250 + 65) / 31.25 = 10.08, std = 1/sqrt(31.25) = 0.17888543819998318
  let x1 = @uncertainties.ufloat(10.0, 0.2, tag="stat1").unwrap()
  let x2 = @uncertainties.ufloat(10.4, 0.4, tag="stat2").unwrap()
  let wm = @uncertainties.weighted_mean([x1, x2]).unwrap()
  assert_approx(wm.nominal_value(), 10.08, 1.0e-14)
  assert_approx(wm.std_dev(), 1.0 / 31.25.sqrt(), 1.0e-14)

  // Shared systematic offset: y_i = stat_i + sys (cannot average down sys!)
  let sys = @uncertainties.ufloat(0.0, 0.5, tag="common_cal").unwrap()
  let y1 = @uncertainties.ufloat(10.0, 0.2, tag="s1").unwrap() + sys
  let y2 = @uncertainties.ufloat(10.2, 0.2, tag="s2").unwrap() + sys
  let wm_corr = @uncertainties.weighted_mean([y1, y2]).unwrap()
  assert_approx(wm_corr.nominal_value(), 10.1, 1.0e-14)
  // Exact std = sqrt(0.5^2 + (0.2^2)/2) = sqrt(0.25 + 0.02) = sqrt(0.27)
  assert_approx(wm_corr.std_dev(), 0.27.sqrt(), 1.0e-14)

  // GLS weighted mean on unequal-variance correlated measurements achieves <= naive variance
  let c_vals = @uncertainties.correlated_values([5.0, 5.2, 4.9], [
    [0.09, 0.05, 0.02],
    [0.05, 0.16, 0.03],
    [0.02, 0.03, 0.04],
  ]).unwrap()
  let gls = @uncertainties.gls_weighted_mean(c_vals).unwrap()
  let naive = @uncertainties.weighted_mean(c_vals).unwrap()
  assert_true(gls.variance() <= naive.variance() + 1.0e-14)
  assert_true(gls.std_dev() > 0.0)
}

///|
test "unumpy linear_fit preserves slope-intercept covariance and bow-tie minimum at x_bar" {
  // Fit y = 2 + 3*x with homoscedastic errors sigma = 0.1 at x = [10, 11, 12, 13, 14]
  let xs = [10.0, 11.0, 12.0, 13.0, 14.0]
  let ys : Array[@uncertainties.UFloat] = []
  for x in xs {
    ys.push(@uncertainties.ufloat(2.0 + 3.0 * x, 0.1, tag="y_meas").unwrap())
  }
  let fit = @uncertainties.linear_fit(xs, ys).unwrap()
  assert_approx(fit.intercept.nominal_value(), 2.0, 1.0e-12)
  assert_approx(fit.slope.nominal_value(), 3.0, 1.0e-12)
  assert_approx(fit.chi2, 0.0, 1.0e-12)
  assert_eq(fit.dof, 3)

  // Slope and intercept MUST be strongly negatively correlated (because x_bar = 12 > 0)
  assert_true(fit.corr_slope_intercept < -0.99)

  // At x_bar = 12.0, prediction std MUST equal sigma / sqrt(n) = 0.1 / sqrt(5)!
  // (Without slope-intercept correlation tracking, naive error would be huge ~0.5!)
  let pred_center = @uncertainties.predict_linear(
    fit,
    @uncertainties.constant(12.0),
  )
  assert_approx(pred_center.nominal_value(), 38.0, 1.0e-12)
  assert_approx(pred_center.std_dev(), 0.1 / 5.0.sqrt(), 1.0e-13)

  // Extrapolating away from x_bar increases uncertainty (bow-tie shape)
  let pred_far = @uncertainties.predict_linear(
    fit,
    @uncertainties.constant(20.0),
  )
  assert_true(pred_far.std_dev() > pred_center.std_dev() * 3.0)
}

///|
test "unumpy vector, matrix-vector, matrix-matrix, and det2/det3 propagation" {
  let a = @uncertainties.ufloat(2.0, 0.1, tag="a").unwrap()
  let b = @uncertainties.ufloat(3.0, 0.2, tag="b").unwrap()
  let c = @uncertainties.ufloat(1.0, 0.05, tag="c").unwrap()
  let d = @uncertainties.ufloat(4.0, 0.15, tag="d").unwrap()

  // 2x2 determinant matches analytical a*d - b*c
  let mat2 = [[a, b], [c, d]]
  let det2 = @uncertainties.udet2(mat2).unwrap()
  assert_approx(det2.nominal_value(), 5.0, 1.0e-15)
  assert_approx((det2 - (a * d - b * c)).std_dev(), 0.0, 1.0e-15)

  // 3x3 diagonal matrix determinant = a * b * d
  let z = @uncertainties.constant(0.0)
  let mat3 = [[a, z, z], [z, b, z], [z, z, d]]
  let det3 = @uncertainties.udet3(mat3).unwrap()
  assert_approx(det3.nominal_value(), 24.0, 1.0e-14)
  assert_approx((det3 - a * b * d).std_dev(), 0.0, 1.0e-14)

  // Matrix-vector product [ [a, b], [c, d] ] * [a, b] preserves self-correlation
  let mv = @uncertainties.umat_vec_mul(mat2, [a, b]).unwrap()
  assert_approx(mv[0].nominal_value(), 13.0, 1.0e-14)
  // mv[0] = a^2 + b^2, d/da = 2a = 4, d/db = 2b = 6
  let expected_std = (16.0 * 0.01 + 36.0 * 0.04).sqrt()
  assert_approx(mv[0].std_dev(), expected_std, 1.0e-13)

  // uvec_dot & uvec_norm
  let dot_self = @uncertainties.uvec_dot([a, b], [a, b]).unwrap()
  let norm_v = @uncertainties.uvec_norm([a, b]).unwrap()
  assert_approx((norm_v * norm_v - dot_self).std_dev(), 0.0, 1.0e-13)
}

///|
test "audit certificate, oracle cross-check, regression diff, and SVG charts" {
  // Classic simple pendulum: g = 4 * pi^2 * L / T^2
  let len = @uncertainties.ufloat(1.000, 0.002, tag="meter_stick").unwrap()
  let period = @uncertainties.ufloat(2.006, 0.005, tag="stopwatch").unwrap()
  let four_pi2 = 4.0 * @math.PI * @math.PI
  let g = len.mul_scalar(four_pi2) / period.pow_const(2.0).unwrap()

  // Audit with independent oracle closure
  let cert = @uncertainties.audit_with_oracle([len, period], g, fn(xs) {
    four_pi2 * xs[0] / (xs[1] * xs[1])
  })
  assert_true(cert.certified)
  assert_true(cert.finite_diff_checked)
  assert_true(cert.max_variance_additivity_error < 1.0e-13)
  assert_true(cert.max_finite_diff_grad_error < 1.0e-9)
  assert_true(cert.max_finite_diff_std_error < 1.0e-9)
  assert_eq(cert.cancellation_sub_max_std, 0.0)
  assert_eq(cert.cancellation_div_max_std, 0.0)

  // Pareto error budget: stopwatch dominates (~86%) over meter_stick (~14%)
  let budget = @uncertainties.build_error_budget("Pendulum Gravity g", g)
  assert_eq(budget.entries.length(), 2)
  assert_eq(budget.entries[0].label, "stopwatch")
  assert_true(budget.entries[0].variance_share > 0.85)
  assert_eq(budget.entries[1].label, "meter_stick")
  assert_approx(budget.sum_variance_shares, 1.0, 1.0e-14)

  // Render Pareto SVG & correlation heatmap SVG
  let svg = @uncertainties.render_error_budget_svg("Pendulum Gravity g", g)
  assert_true(svg.has_prefix("<svg "))
  assert_true(svg.contains("CERTIFIED"))
  assert_true(svg.contains("stopwatch"))
  assert_true(svg.contains("meter_stick"))
  assert_true(svg.contains("</svg>"))

  let hm = @uncertainties.render_correlation_matrix_svg(
    "Pendulum Correlations",
    ["L", "T", "g"],
    [len, period, g],
  ).unwrap()
  assert_true(hm.has_prefix("<svg "))
  assert_true(hm.contains("</svg>"))

  // Regression diff: identical passes, shifted fails
  let d_ok = @uncertainties.compare_ufloats(
    [("g", g)],
    [("g", g)],
    1.0e-12,
    1.0e-12,
  ).unwrap()
  assert_true(d_ok.within_tolerance)

  let g_shift = g.add_scalar(0.05)
  let d_fail = @uncertainties.compare_ufloats(
    [("g", g)],
    [("g", g_shift)],
    0.01,
    0.01,
  ).unwrap()
  assert_false(d_fail.within_tolerance)
}

///|
test "expression evaluator and JSON problem spec end-to-end" {
  let spec =
    #|{
    #|  "title": "Snell Law Refractive Index",
    #|  "variables": [
    #|    { "name": "theta1_deg", "value": "45.0 +/- 0.2", "tag": "goniometer_inc" },
    #|    { "name": "theta2_deg", "value": "28.1(1)", "tag": "goniometer_ref" }
    #|  ],
    #|  "expressions": [
    #|    { "name": "n_glass", "expr": "sin(radians(theta1_deg)) / sin(radians(theta2_deg))" },
    #|    { "name": "cancel_check", "expr": "n_glass - sin(radians(theta1_deg)) / sin(radians(theta2_deg))" }
    #|  ]
    #|}
  let res = @uncertainties.eval_problem_json(spec).unwrap()
  assert_true(res.audit.certified)
  assert_eq(res.names.length(), 2)
  assert_approx(res.values[0].nominal_value(), 1.5012, 1.0e-3)
  assert_true(res.values[0].std_dev() > 0.005)
  assert_approx(res.values[1].nominal_value(), 0.0, 1.0e-15)
  assert_approx(res.values[1].std_dev(), 0.0, 1.0e-15)
}
