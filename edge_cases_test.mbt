///|
fn assert_near_edge(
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
test "edge: extreme magnitude division cancellation without squaring overflow" {
  // Naive (dx*y - x*dy)/(y*y) overflows at y = 1e200; our (dx - (x/y)*dy)/y stays exact!
  let huge = @uncertainties.ufloat(1.0e200, 1.0e198, tag="huge").unwrap()
  let ratio = huge / huge
  assert_eq(ratio.nominal_value(), 1.0)
  assert_eq(ratio.std_dev(), 0.0)

  let tiny = @uncertainties.ufloat(1.0e-200, 1.0e-202, tag="tiny").unwrap()
  let ratio_t = tiny / tiny
  assert_eq(ratio_t.nominal_value(), 1.0)
  assert_eq(ratio_t.std_dev(), 0.0)
}

///|
test "edge: multi-stage nonlinear correlation tracking (Ohm's law P = V^2/R = I^2*R = V*I)" {
  let v = @uncertainties.ufloat(12.0, 0.05, tag="voltmeter").unwrap()
  let r = @uncertainties.ufloat(4.0, 0.08, tag="ohmmeter").unwrap()
  let current = v / r // I = 3.0 A, correlated with V and R!

  // Three equivalent power formulas MUST yield identical nominal, std_dev, and zero difference!
  let p_vr = v * v / r
  let p_ir = current * current * r
  let p_vi = v * current

  assert_near_edge(p_vr.nominal_value(), 36.0, 1.0e-13)
  assert_near_edge(p_ir.nominal_value(), 36.0, 1.0e-13)
  assert_near_edge(p_vi.nominal_value(), 36.0, 1.0e-13)

  assert_near_edge((p_vr - p_ir).std_dev(), 0.0, 1.0e-13)
  assert_near_edge((p_vr - p_vi).std_dev(), 0.0, 1.0e-13)
  assert_near_edge((p_ir - p_vi).std_dev(), 0.0, 1.0e-13)

  // Check exact correlation between V and I:
  // Cov(V, V/R) = (1/R) * var(V) > 0
  let corr = @uncertainties.correlation_matrix([v, r, current, p_vr]).unwrap()
  assert_true(corr[0][2] > 0.0)
  assert_true(corr[1][2] < 0.0)
  assert_true(corr[1][3] < 0.0)
}

///|
test "edge: formatting carries, negative numbers, large/small exponents, and zero nominal" {
  // Rounding carry on std_dev: 0.996 +/- 0.097 -> PDG rounds 0.097 up to 0.10 (2 sig figs)
  let c1 = @uncertainties.ufloat(0.996, 0.097).unwrap()
  assert_eq(@uncertainties.format_pm(c1), "1.00 +/- 0.10")
  assert_eq(@uncertainties.format_short(c1), "1.00(10)")

  // Negative nominal with uncertainty
  let neg = @uncertainties.ufloat(-12.34, 0.25).unwrap()
  assert_eq(@uncertainties.format_pm(neg), "-12.34 +/- 0.25")
  assert_eq(@uncertainties.format_short(neg), "-12.34(25)")
  assert_eq(@uncertainties.format_latex(neg), "-12.34 \\pm 0.25")

  // Zero nominal with positive uncertainty
  let z_nom = @uncertainties.ufloat(0.0, 0.035).unwrap()
  assert_eq(@uncertainties.format_pm(z_nom), "0.000 +/- 0.035")
  assert_eq(@uncertainties.format_short(z_nom), "0.000(35)")

  // Large value auto scientific notation (>= 1e6)
  let big = @uncertainties.ufloat(2.99792458e8, 5.0e3).unwrap()
  let pm_big = @uncertainties.format_pm(big)
  assert_true(pm_big.contains("e8"))
  let rt_big = @uncertainties.ufloat_fromstr(pm_big).unwrap()
  assert_near_edge(rt_big.nominal_value(), 2.997925e8, 1.0e3)
  assert_near_edge(rt_big.std_dev(), 5.0e3, 1.0)

  // Forced scientific=false on small value & scientific=true on unity
  let u = @uncertainties.ufloat(1.23, 0.04).unwrap()
  assert_eq(@uncertainties.format_pm(u, scientific=true), "(1.23 +/- 0.04)e0")
  let small = @uncertainties.ufloat(0.000123, 0.000004).unwrap()
  assert_eq(
    @uncertainties.format_pm(small, scientific=false),
    "0.000123 +/- 0.000004",
  )

  // Positive precision exponent (uncertainty >= 10, fixed point)
  let coarse = @uncertainties.ufloat(1234.0, 50.0).unwrap()
  assert_eq(@uncertainties.format_pm(coarse), "1230 +/- 50")
  assert_eq(@uncertainties.format_short(coarse), "1230(50)")
  let rt_coarse = @uncertainties.ufloat_fromstr("1230(50)").unwrap()
  assert_near_edge(rt_coarse.nominal_value(), 1230.0, 1.0e-12)
  assert_near_edge(rt_coarse.std_dev(), 50.0, 1.0e-12)
}

///|
test "edge: 6x6 correlated covariance matrix and partial-zero-variance PSD recovery" {
  // 6-variable tridiagonal SPD covariance matrix
  let n = 6
  let noms = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]
  let cov : Array[Array[Double]] = Array::makei(n, fn(i) {
    Array::makei(n, fn(j) {
      if i == j {
        0.25 + 0.05 * i.to_double()
      } else if (i - j).abs() == 1 {
        0.08
      } else if (i - j).abs() == 2 {
        -0.02
      } else {
        0.0
      }
    })
  })
  let vars = @uncertainties.correlated_values(noms, cov).unwrap()
  let got = @uncertainties.covariance_matrix(vars)
  for i in 0..<n {
    for j in 0..<n {
      assert_near_edge(got[i][j], cov[i][j], 1.0e-12)
    }
  }
  let cert = @uncertainties.audit_uncertainties(vars)
  assert_true(cert.certified)
  assert_true(cert.min_covariance_eigenvalue > 0.0)

  // Mixed zero-variance + correlated variables (rank 1 in 3D)
  let cov_deg = [[0.04, 0.0, 0.06], [0.0, 0.0, 0.0], [0.06, 0.0, 0.09]]
  let deg = @uncertainties.correlated_values([1.0, 5.0, 2.0], cov_deg).unwrap()
  assert_eq(deg[1].std_dev(), 0.0)
  assert_near_edge(deg[0].std_dev(), 0.2, 1.0e-13)
  assert_near_edge(deg[2].std_dev(), 0.3, 1.0e-13)
  // 3*deg[0] - 2*deg[2] has zero variance because rho(0,2) = +1!
  assert_near_edge(
    (deg[0].mul_scalar(3.0) - deg[2].mul_scalar(2.0)).std_dev(),
    0.0,
    1.0e-13,
  )
}

///|
test "edge: unumpy & expr boundary diagnostics" {
  assert_true(@uncertainties.arithmetic_mean([]) is Err(DimensionMismatch(_)))
  assert_true(@uncertainties.weighted_mean([]) is Err(DimensionMismatch(_)))
  assert_true(
    @uncertainties.weighted_mean([@uncertainties.constant(1.0)])
    is Err(ZeroStdDev(_)),
  )
  assert_true(
    @uncertainties.linear_fit([1.0], [@uncertainties.constant(2.0)])
    is Err(DimensionMismatch(_)),
  )
  assert_true(
    @uncertainties.linear_fit([2.0, 2.0], [
      @uncertainties.ufloat(1.0, 0.1).unwrap(),
      @uncertainties.ufloat(2.0, 0.1).unwrap(),
    ])
    is Err(SingularSystem(_)),
  )
  assert_true(
    @uncertainties.udet2([[@uncertainties.constant(1.0)]])
    is Err(DimensionMismatch(_)),
  )
  assert_true(
    @uncertainties.udet3([[@uncertainties.constant(1.0)]])
    is Err(DimensionMismatch(_)),
  )
  assert_true(
    @uncertainties.uvec_dot([@uncertainties.constant(1.0)], [
      @uncertainties.constant(1.0),
      @uncertainties.constant(2.0),
    ])
    is Err(DimensionMismatch(_)),
  )

  // Expression evaluator diagnostics
  let env : Map[String, @uncertainties.UFloat] = Map([])
  assert_true(@uncertainties.eval_expression("", env) is Err(EvalError(_)))
  assert_true(
    @uncertainties.eval_expression("unknown_var + 1", env) is Err(EvalError(_)),
  )
  assert_true(
    @uncertainties.eval_expression("no_such_fn(1)", env) is Err(EvalError(_)),
  )
  assert_true(
    @uncertainties.eval_expression("1 / 0", env) is Err(DivisionByZero(_)),
  )
  assert_true(
    @uncertainties.eval_expression("(1 + 2", env) is Err(EvalError(_)),
  )
  assert_true(
    @uncertainties.eval_expression("sqrt(-1)", env)
    is Err(DomainError("sqrt", _)),
  )
  assert_true(
    @uncertainties.eval_problem_json("{not json") is Err(ParseError(_)),
  )
}

///|
test "edge: wrap_with_grad and wrap_binary exact propagation" {
  let x = @uncertainties.ufloat(2.0, 0.05, tag="x").unwrap()
  let y = @uncertainties.ufloat(3.0, 0.1, tag="y").unwrap()
  // f(x, y) = x^2 * y + ln(x + y)
  let analytic = @uncertainties.wrap_with_grad(
    fn(a) { a[0] * a[0] * a[1] + @math.ln(a[0] + a[1]) },
    fn(a) {
      [
        2.0 * a[0] * a[1] + 1.0 / (a[0] + a[1]),
        a[0] * a[0] + 1.0 / (a[0] + a[1]),
      ]
    },
    [x, y],
  ).unwrap()
  let numeric = @uncertainties.wrap_binary(
    fn(a, b) { a * a * b + @math.ln(a + b) },
    x,
    y,
  ).unwrap()
  let direct = x * x * y + @uncertainties.log(x + y).unwrap()
  assert_near_edge((analytic - direct).std_dev(), 0.0, 1.0e-14)
  assert_near_edge((numeric - direct).std_dev(), 0.0, 1.0e-10)
}

///|
test "edge: JSON problem spec with correlated_groups" {
  let spec =
    #|{
    #|  "title": "Correlated Fit Parameters",
    #|  "correlated_groups": [
    #|    {
    #|      "names": ["a", "b"],
    #|      "nominals": [2.0, 3.0],
    #|      "std_devs": [0.5, 0.05],
    #|      "correlation": [[1.0, -0.95], [-0.95, 1.0]]
    #|    }
    #|  ],
    #|  "expressions": [
    #|    { "name": "y_at_10", "expr": "a + b * 10" },
    #|    { "name": "ratio", "expr": "b / a" }
    #|  ]
    #|}
  let res = @uncertainties.eval_problem_json(spec).unwrap()
  assert_true(res.audit.certified)
  assert_near_edge(res.values[0].nominal_value(), 32.0, 1.0e-14)
  // Var(a + 10b) = 0.25 + 100*0.0025 + 2*10*(-0.95)*0.5*0.05 = 0.50 - 0.475 = 0.025 -> std = sqrt(0.025)
  assert_near_edge(res.values[0].std_dev(), 0.025.sqrt(), 1.0e-12)
}
