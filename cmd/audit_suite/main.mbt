///|
fn ufloat_summary(name : String, u : @uncertainties.UFloat) -> Json {
  {
    "name": ToJson::to_json(name),
    "nominal": ToJson::to_json(u.nominal_value()),
    "std_dev": ToJson::to_json(u.std_dev()),
    "variance": ToJson::to_json(u.variance()),
    "pm": ToJson::to_json(@uncertainties.format_pm(u)),
    "short": ToJson::to_json(@uncertainties.format_short(u)),
    "latex": ToJson::to_json(@uncertainties.format_latex(u)),
  }
}

///|
fn main {
  // 1. Classic physics & nonlinear compositions
  let len = @uncertainties.ufloat(1.0, 0.002, tag="meter_stick").unwrap()
  let period = @uncertainties.ufloat(2.006, 0.005, tag="stopwatch").unwrap()
  let four_pi2 = 4.0 * @math.PI * @math.PI
  let g_pendulum = len.mul_scalar(four_pi2) / period.pow_const(2.0).unwrap()

  let v = @uncertainties.ufloat(12.0, 0.05, tag="voltmeter").unwrap()
  let r = @uncertainties.ufloat(4.0, 0.08, tag="ohmmeter").unwrap()
  let p_ohm = v * v / r
  let i_ohm = v / r
  let ohm_cancel = p_ohm - v * i_ohm

  let th1 = @uncertainties.ufloat(45.0, 0.2, tag="inc_angle").unwrap()
  let th2 = @uncertainties.ufloat(28.1, 0.1, tag="ref_angle").unwrap()
  let n_snell = @uncertainties.sin(@uncertainties.radians(th1)) /
    @uncertainties.sin(@uncertainties.radians(th2))

  // 2. Full umath oracle battery on x = 0.65 +/- 0.02, y = 2.3 +/- 0.05, z = 3.4 +/- 0.05
  let x = @uncertainties.ufloat(0.65, 0.02, tag="x").unwrap()
  let y = @uncertainties.ufloat(2.3, 0.05, tag="y").unwrap()
  let z = @uncertainties.ufloat(3.4, 0.05, tag="z").unwrap()

  let umath_cases : Array[(String, @uncertainties.UFloat)] = [
    ("sqrt_y", @uncertainties.sqrt(y).unwrap()),
    ("exp_x", @uncertainties.exp(x)),
    ("expm1_x", @uncertainties.expm1(x)),
    ("log_y", @uncertainties.log(y).unwrap()),
    ("log10_y", @uncertainties.log10(y).unwrap()),
    ("log2_y", @uncertainties.log2(y).unwrap()),
    ("log1p_x", @uncertainties.log1p(x).unwrap()),
    ("sin_x", @uncertainties.sin(x)),
    ("cos_x", @uncertainties.cos(x)),
    ("tan_x", @uncertainties.tan(x).unwrap()),
    ("asin_x", @uncertainties.asin(x).unwrap()),
    ("acos_x", @uncertainties.acos(x).unwrap()),
    ("atan_x", @uncertainties.atan(x)),
    ("atan2_yx", @uncertainties.atan2(y, x).unwrap()),
    ("sinh_x", @uncertainties.sinh(x)),
    ("cosh_x", @uncertainties.cosh(x)),
    ("tanh_x", @uncertainties.tanh(x)),
    ("asinh_x", @uncertainties.asinh(x)),
    ("acosh_y", @uncertainties.acosh(y).unwrap()),
    ("atanh_x", @uncertainties.atanh(x).unwrap()),
    ("hypot_xy", @uncertainties.hypot(x, y).unwrap()),
    ("fabs_neg", @uncertainties.fabs(-y)),
    ("degrees_x", @uncertainties.degrees(x)),
    ("radians_y", @uncertainties.radians(y)),
    ("erf_x", @uncertainties.erf(x)),
    ("erfc_y", @uncertainties.erfc(y)),
    ("gamma_z", @uncertainties.gamma(z).unwrap()),
    ("lgamma_z", @uncertainties.lgamma(z).unwrap()),
    ("pow_yx", y.pow(x).unwrap()),
  ]

  // 3. Correlated 3x3 multivariate nonlinear propagation
  let corr_vars = @uncertainties.correlated_values([1.5, 2.5, 0.8], [
    [0.04, 0.025, -0.01],
    [0.025, 0.09, 0.018],
    [-0.01, 0.018, 0.0225],
  ]).unwrap()
  let c0 = corr_vars[0]
  let c1 = corr_vars[1]
  let c2 = corr_vars[2]
  let f1 = c0 * c1 + @uncertainties.exp(c2)
  let f2 = @uncertainties.sin(c0) / @uncertainties.sqrt(c1).unwrap() + c2 * c2
  let f3 = @uncertainties.log(c0 + c1).unwrap() * @uncertainties.erf(c2)
  let f_cov = @uncertainties.covariance_matrix([f1, f2, f3])
  let f_corr = @uncertainties.correlation_matrix([f1, f2, f3]).unwrap()

  // 4. Weighted linear regression & correlated prediction
  let xs = [10.0, 11.0, 12.0, 13.0, 14.0]
  let ys = [
    @uncertainties.ufloat(32.05, 0.12).unwrap(),
    @uncertainties.ufloat(34.92, 0.10).unwrap(),
    @uncertainties.ufloat(38.08, 0.11).unwrap(),
    @uncertainties.ufloat(40.96, 0.09).unwrap(),
    @uncertainties.ufloat(44.04, 0.12).unwrap(),
  ]
  let fit = @uncertainties.linear_fit(xs, ys).unwrap()
  let pred_12 = @uncertainties.predict_linear(
    fit,
    @uncertainties.constant(12.0),
  )
  let pred_20 = @uncertainties.predict_linear(
    fit,
    @uncertainties.constant(20.0),
  )

  // 5. Matrix determinant 3x3 with correlated entries
  let det3 = @uncertainties.udet3([
    [c0, c1, @uncertainties.constant(1.0)],
    [c2, c0, c1],
    [@uncertainties.constant(0.5), c2, c0],
  ]).unwrap()

  // 6. Independent audit certificates
  let cert_all = @uncertainties.audit_uncertainties([
    g_pendulum,
    p_ohm,
    n_snell,
    f1,
    f2,
    f3,
    fit.slope,
    fit.intercept,
    pred_12,
    pred_20,
    det3,
  ])
  let cert_pendulum_oracle = @uncertainties.audit_with_oracle(
    [len, period],
    g_pendulum,
    fn(a) { four_pi2 * a[0] / (a[1] * a[1]) },
  )

  let umath_json : Array[Json] = []
  for pair in umath_cases {
    umath_json.push(ufloat_summary(pair.0, pair.1))
  }

  let payload : Json = {
    "ok": ToJson::to_json(cert_all.certified && cert_pendulum_oracle.certified),
    "schema": ToJson::to_json("moonbit.uncertainties.v1"),
    "physics": {
      "pendulum_g": ufloat_summary("pendulum_g", g_pendulum),
      "ohm_power": ufloat_summary("ohm_power", p_ohm),
      "ohm_cancel": ufloat_summary("ohm_cancel", ohm_cancel),
      "snell_n": ufloat_summary("snell_n", n_snell),
    },
    "umath": Json::array(umath_json),
    "correlated_nonlinear": {
      "f1": ufloat_summary("f1", f1),
      "f2": ufloat_summary("f2", f2),
      "f3": ufloat_summary("f3", f3),
      "covariance": ToJson::to_json(f_cov),
      "correlation": ToJson::to_json(f_corr),
    },
    "regression": {
      "slope": ufloat_summary("slope", fit.slope),
      "intercept": ufloat_summary("intercept", fit.intercept),
      "cov_slope_intercept": ToJson::to_json(fit.cov_slope_intercept),
      "corr_slope_intercept": ToJson::to_json(fit.corr_slope_intercept),
      "chi2": ToJson::to_json(fit.chi2),
      "pred_12": ufloat_summary("pred_12", pred_12),
      "pred_20": ufloat_summary("pred_20", pred_20),
    },
    "det3": ufloat_summary("det3", det3),
    "audit_all": ToJson::to_json(cert_all),
    "audit_pendulum_oracle": ToJson::to_json(cert_pendulum_oracle),
  }
  println(payload.stringify())
}
