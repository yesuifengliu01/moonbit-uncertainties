///|
fn assert_near(actual : Double, expected : Double, tol : Double) -> Unit raise {
  let diff = (actual - expected).abs()
  assert_true(
    diff <= tol,
    msg="expected \{expected} +/- \{tol}, got \{actual} (diff=\{diff})",
  )
}

///|
fn check_unary_vs_fd(
  name : String,
  u : @uncertainties.UFloat,
  uf : (@uncertainties.UFloat) -> @uncertainties.UFloat,
  sf : (Double) -> Double,
  tol : Double,
) -> Unit raise {
  let res = uf(u)
  let wrapped = @uncertainties.wrap_unary(sf, u).unwrap()
  let d_nom = (res.nominal_value() - wrapped.nominal_value()).abs()
  let d_std = (res.std_dev() - wrapped.std_dev()).abs()
  assert_true(d_nom <= tol, msg="\{name}: nominal mismatch \{d_nom} > \{tol}")
  assert_true(
    d_std <= tol,
    msg="\{name}: std_dev mismatch \{d_std} > \{tol} (got \{res.std_dev()}, fd \{wrapped.std_dev()})",
  )
}

///|
test "umath elementary, trigonometric, and hyperbolic derivatives match finite differences" {
  let x = @uncertainties.ufloat(0.65, 0.02, tag="x").unwrap()
  let big = @uncertainties.ufloat(2.3, 0.05, tag="big").unwrap()

  check_unary_vs_fd("exp", x, @uncertainties.exp, @math.exp, 1.0e-11)
  check_unary_vs_fd("expm1", x, @uncertainties.expm1, @math.expm1, 1.0e-11)
  check_unary_vs_fd("sin", x, @uncertainties.sin, @math.sin, 1.0e-11)
  check_unary_vs_fd("cos", x, @uncertainties.cos, @math.cos, 1.0e-11)
  check_unary_vs_fd("atan", x, @uncertainties.atan, @math.atan, 1.0e-11)
  check_unary_vs_fd("sinh", x, @uncertainties.sinh, @math.sinh, 1.0e-11)
  check_unary_vs_fd("cosh", x, @uncertainties.cosh, @math.cosh, 1.0e-11)
  check_unary_vs_fd("tanh", x, @uncertainties.tanh, @math.tanh, 1.0e-11)
  check_unary_vs_fd("asinh", x, @uncertainties.asinh, @math.asinh, 1.0e-11)
  check_unary_vs_fd(
    "fabs_pos",
    x,
    @uncertainties.fabs,
    fn(v) { v.abs() },
    1.0e-11,
  )
  check_unary_vs_fd(
    "fabs_neg",
    @uncertainties.ufloat(-1.4, 0.03).unwrap(),
    @uncertainties.fabs,
    fn(v) { v.abs() },
    1.0e-11,
  )
  check_unary_vs_fd(
    "degrees",
    x,
    @uncertainties.degrees,
    fn(v) { v * 180.0 / @math.PI },
    1.0e-10,
  )
  check_unary_vs_fd(
    "radians",
    big,
    @uncertainties.radians,
    fn(v) { v * @math.PI / 180.0 },
    1.0e-11,
  )

  // Domain-checked unary functions
  check_unary_vs_fd(
    "sqrt",
    big,
    fn(u) { @uncertainties.sqrt(u).unwrap() },
    fn(v) { v.sqrt() },
    1.0e-11,
  )
  check_unary_vs_fd(
    "log",
    big,
    fn(u) { @uncertainties.log(u).unwrap() },
    @math.ln,
    1.0e-11,
  )
  check_unary_vs_fd(
    "log10",
    big,
    fn(u) { @uncertainties.log10(u).unwrap() },
    @math.log10,
    1.0e-11,
  )
  check_unary_vs_fd(
    "log2",
    big,
    fn(u) { @uncertainties.log2(u).unwrap() },
    @math.log2,
    1.0e-11,
  )
  check_unary_vs_fd(
    "log1p",
    x,
    fn(u) { @uncertainties.log1p(u).unwrap() },
    @math.ln_1p,
    1.0e-11,
  )
  check_unary_vs_fd(
    "tan",
    x,
    fn(u) { @uncertainties.tan(u).unwrap() },
    @math.tan,
    1.0e-10,
  )
  check_unary_vs_fd(
    "asin",
    x,
    fn(u) { @uncertainties.asin(u).unwrap() },
    @math.asin,
    1.0e-11,
  )
  check_unary_vs_fd(
    "acos",
    x,
    fn(u) { @uncertainties.acos(u).unwrap() },
    @math.acos,
    1.0e-11,
  )
  check_unary_vs_fd(
    "acosh",
    big,
    fn(u) { @uncertainties.acosh(u).unwrap() },
    @math.acosh,
    1.0e-11,
  )
  check_unary_vs_fd(
    "atanh",
    x,
    fn(u) { @uncertainties.atanh(u).unwrap() },
    @math.atanh,
    1.0e-11,
  )
}

///|
test "umath identities with correlation cancellation (sin^2+cos^2==1, exp(log(x))==x)" {
  let theta = @uncertainties.ufloat(0.73, 0.04, tag="theta").unwrap()
  let s = @uncertainties.sin(theta)
  let c = @uncertainties.cos(theta)
  let pythag = s * s + c * c
  assert_near(pythag.nominal_value(), 1.0, 1.0e-15)
  assert_near(pythag.std_dev(), 0.0, 1.0e-14)

  // exp(log(x)) == x with zero error on difference
  let x = @uncertainties.ufloat(3.7, 0.15, tag="x").unwrap()
  let rt_exp = @uncertainties.exp(@uncertainties.log(x).unwrap())
  assert_near(rt_exp.nominal_value(), 3.7, 1.0e-14)
  assert_near((rt_exp - x).std_dev(), 0.0, 1.0e-14)

  // erf(x) + erfc(x) == 1 +/- 0!
  let erf_sum = @uncertainties.erf(theta) + @uncertainties.erfc(theta)
  assert_near(erf_sum.nominal_value(), 1.0, 1.0e-15)
  assert_near(erf_sum.std_dev(), 0.0, 1.0e-15)

  // atan2(sin(theta), cos(theta)) == theta!
  let rec_theta = @uncertainties.atan2(s, c).unwrap()
  assert_near(rec_theta.nominal_value(), 0.73, 1.0e-14)
  assert_near((rec_theta - theta).std_dev(), 0.0, 1.0e-14)

  // hypot(3*x, 4*x) == 5*x!
  let h = @uncertainties.hypot(x.mul_scalar(3.0), x.mul_scalar(4.0)).unwrap()
  assert_near(h.nominal_value(), 5.0 * 3.7, 1.0e-13)
  assert_near((h - x.mul_scalar(5.0)).std_dev(), 0.0, 1.0e-13)

  // log_base(x, b) vs log(x) / log(b)
  let b = @uncertainties.ufloat(2.5, 0.05, tag="b").unwrap()
  let lb1 = @uncertainties.log_base(x, b).unwrap()
  let lb2 = @uncertainties.log(x).unwrap() / @uncertainties.log(b).unwrap()
  assert_near((lb1 - lb2).nominal_value(), 0.0, 1.0e-14)
  assert_near((lb1 - lb2).std_dev(), 0.0, 1.0e-14)

  // radians(degrees(theta)) == theta
  let rad_rt = @uncertainties.radians(@uncertainties.degrees(theta))
  assert_near((rad_rt - theta).std_dev(), 0.0, 1.0e-14)
}

///|
test "umath special functions erf, erfc, gamma, lgamma, digamma precision and derivatives" {
  // Known reference values
  assert_near(@uncertainties.erf_f64(0.0), 0.0, 1.0e-15)
  assert_near(@uncertainties.erf_f64(1.0), 0.8427007929497149, 1.0e-14)
  assert_near(@uncertainties.erf_f64(2.0), 0.9953222650189527, 1.0e-14)
  assert_near(@uncertainties.erfc_f64(2.0), 0.004677734981047265, 1.0e-14)
  assert_near(@uncertainties.erfc_f64(4.0), 1.541725790028002e-8, 1.0e-20)
  assert_near(@uncertainties.erf_f64(-1.0), -0.8427007929497149, 1.0e-14)

  // Gamma and digamma reference values:
  // Gamma(0.5) = sqrt(pi), Gamma(5) = 24, Gamma(-0.5) = -2*sqrt(pi)
  assert_near(@uncertainties.gamma_f64(0.5).unwrap(), @math.PI.sqrt(), 1.0e-14)
  assert_near(@uncertainties.gamma_f64(5.0).unwrap(), 24.0, 1.0e-13)
  assert_near(
    @uncertainties.gamma_f64(-0.5).unwrap(),
    -2.0 * @math.PI.sqrt(),
    1.0e-13,
  )
  assert_near(@uncertainties.lgamma_f64(5.0).unwrap(), @math.ln(24.0), 1.0e-14)
  // psi(1) = -gamma_Euler = -0.5772156649015329
  assert_near(
    @uncertainties.digamma_f64(1.0).unwrap(),
    -0.5772156649015329,
    1.0e-13,
  )
  // psi(2) = 1 - gamma_Euler = 0.4227843350984671
  assert_near(
    @uncertainties.digamma_f64(2.0).unwrap(),
    0.4227843350984671,
    1.0e-13,
  )
  // psi(0.5) = -gamma_Euler - 2*ln(2) = -1.9635100260214235
  assert_near(
    @uncertainties.digamma_f64(0.5).unwrap(),
    -1.9635100260214235,
    1.0e-13,
  )

  // Propagated derivatives vs finite differences
  let z1 = @uncertainties.ufloat(1.2, 0.03).unwrap()
  let z2 = @uncertainties.ufloat(3.4, 0.05).unwrap()
  let zneg = @uncertainties.ufloat(-1.3, 0.02).unwrap()
  check_unary_vs_fd(
    "erf", z1, @uncertainties.erf, @uncertainties.erf_f64, 1.0e-11,
  )
  check_unary_vs_fd(
    "erfc", z2, @uncertainties.erfc, @uncertainties.erfc_f64, 1.0e-11,
  )
  check_unary_vs_fd(
    "gamma_pos",
    z2,
    fn(u) { @uncertainties.gamma(u).unwrap() },
    fn(v) { @uncertainties.gamma_f64(v).unwrap() },
    1.0e-9,
  )
  check_unary_vs_fd(
    "gamma_neg",
    zneg,
    fn(u) { @uncertainties.gamma(u).unwrap() },
    fn(v) { @uncertainties.gamma_f64(v).unwrap() },
    1.0e-9,
  )
  check_unary_vs_fd(
    "lgamma",
    z2,
    fn(u) { @uncertainties.lgamma(u).unwrap() },
    fn(v) { @uncertainties.lgamma_f64(v).unwrap() },
    1.0e-10,
  )
  // Verify log(gamma(z)) == lgamma(z) with exact cancellation!
  let diff_lg = @uncertainties.log(@uncertainties.gamma(z2).unwrap()).unwrap() -
    @uncertainties.lgamma(z2).unwrap()
  assert_near(diff_lg.nominal_value(), 0.0, 1.0e-13)
  assert_near(diff_lg.std_dev(), 0.0, 1.0e-13)
}

///|
test "umath domain and derivative singularity diagnostics" {
  let u0 = @uncertainties.ufloat(0.0, 0.01).unwrap()
  let uneg = @uncertainties.ufloat(-1.0, 0.01).unwrap()
  let u1 = @uncertainties.ufloat(1.0, 0.01).unwrap()
  let u2 = @uncertainties.ufloat(2.0, 0.01).unwrap()

  // sqrt
  assert_true(@uncertainties.sqrt(uneg) is Err(DomainError("sqrt", _)))
  assert_true(
    @uncertainties.sqrt(u0) is Err(DerivativeSingularity("sqrt", _, _)),
  )
  assert_eq(
    @uncertainties.sqrt(@uncertainties.constant(0.0)).unwrap().nominal_value(),
    0.0,
  )

  // log / log10 / log2 / log1p
  assert_true(@uncertainties.log(u0) is Err(DomainError("log", _)))
  assert_true(@uncertainties.log10(uneg) is Err(DomainError("log10", _)))
  assert_true(@uncertainties.log2(u0) is Err(DomainError("log2", _)))
  assert_true(@uncertainties.log1p(uneg) is Err(DomainError("log1p", _)))

  // asin / acos / acosh / atanh
  assert_true(@uncertainties.asin(u2) is Err(DomainError("asin", _)))
  assert_true(
    @uncertainties.asin(u1) is Err(DerivativeSingularity("asin", _, _)),
  )
  assert_true(
    @uncertainties.acos(u1) is Err(DerivativeSingularity("acos", _, _)),
  )
  assert_true(@uncertainties.acosh(u0) is Err(DomainError("acosh", _)))
  assert_true(
    @uncertainties.acosh(u1) is Err(DerivativeSingularity("acosh", _, _)),
  )
  assert_true(@uncertainties.atanh(u1) is Err(DomainError("atanh", _)))

  // atan2 / hypot singularities at origin
  assert_true(
    @uncertainties.atan2(u0, u0) is Err(DerivativeSingularity("atan2", _, _)),
  )
  assert_true(
    @uncertainties.hypot(u0, u0) is Err(DerivativeSingularity("hypot", _, _)),
  )

  // gamma / lgamma poles at 0, -1, -2
  assert_true(@uncertainties.gamma(u0) is Err(DomainError("gamma", _)))
  assert_true(@uncertainties.gamma(uneg) is Err(DomainError("gamma", _)))
  assert_true(@uncertainties.lgamma(uneg) is Err(DomainError("lgamma", _)))
}
