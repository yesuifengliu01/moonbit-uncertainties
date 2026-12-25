///|
fn main {
  println("==================================================================")
  println("  MoonBit Uncertainties (yesuifengliu/uncertainties) Physics Demo")
  println("==================================================================")

  // 1. Simple Pendulum: g = 4 * pi^2 * L / T^2
  let length = @uncertainties.ufloat_fromstr("1.000(2)", tag="meter_stick").unwrap()
  let period = @uncertainties.ufloat_fromstr("2.006 +/- 0.005", tag="stopwatch").unwrap()
  let g = length.mul_scalar(4.0 * @math.PI * @math.PI) /
    period.pow_const(2.0).unwrap()
  let g_budget = @uncertainties.build_error_budget("Pendulum g", g)
  println("\n[1] Simple Pendulum Gravity Determination: g = 4*pi^2*L / T^2")
  println("    L = \{@uncertainties.format_pm_unicode(length)} m")
  println("    T = \{@uncertainties.format_pm_unicode(period)} s")
  println(
    "    g = \{@uncertainties.format_pm_unicode(g)} m/s^2  [short: \{@uncertainties.format_short(g)} | LaTeX: \{@uncertainties.format_latex(g)}]",
  )
  for e in g_budget.entries {
    let pct = (e.variance_share * 1000.0).round() / 10.0
    println(
      "      - \{e.label}: \{pct}% of variance (delta = +/- \{e.contribution})",
    )
  }

  // 2. Ohm's Law Power Equivalence & Exact Correlation Cancellation
  let v = @uncertainties.ufloat(12.0, 0.05, tag="voltmeter").unwrap()
  let r = @uncertainties.ufloat(4.0, 0.08, tag="ohmmeter").unwrap()
  let current = v / r
  let p_vr = v * v / r
  let p_vi = v * current
  let p_ir = current * current * r
  println("\n[2] Ohm's Law Power & Exact Correlation Cancellation")
  println(
    "    V = \{@uncertainties.format_pm(v)} V, R = \{@uncertainties.format_pm(r)} Ohm",
  )
  println("    I = V/R = \{@uncertainties.format_pm(current)} A")
  println("    P(V^2/R) = \{@uncertainties.format_pm(p_vr)} W")
  println("    P(V*I)   = \{@uncertainties.format_pm(p_vi)} W")
  println("    P(I^2*R) = \{@uncertainties.format_pm(p_ir)} W")
  println(
    "    Exact cancellation check: std(P_vr - P_vi) = \{(p_vr - p_vi).std_dev()}, std(P_vr - P_ir) = \{(p_vr - p_ir).std_dev()}",
  )

  // 3. Optical Snell's Law & Brewster Angle
  let theta1 = @uncertainties.ufloat_fromstr("45.0 +/- 0.2", tag="inc_angle").unwrap()
  let theta2 = @uncertainties.ufloat_fromstr("28.1(1)", tag="ref_angle").unwrap()
  let n_glass = @uncertainties.sin(@uncertainties.radians(theta1)) /
    @uncertainties.sin(@uncertainties.radians(theta2))
  let brewster = @uncertainties.degrees(@uncertainties.atan(n_glass))
  println("\n[3] Snell's Law Refractive Index & Brewster Angle")
  println("    n_glass        = \{@uncertainties.format_pm_unicode(n_glass)}")
  println(
    "    Brewster angle = \{@uncertainties.format_pm_unicode(brewster)} deg",
  )

  // 4. Weighted Linear Regression & Correlated Prediction
  let xs = [10.0, 11.0, 12.0, 13.0, 14.0]
  let ys = [
    @uncertainties.ufloat(32.05, 0.12, tag="y0").unwrap(),
    @uncertainties.ufloat(34.92, 0.10, tag="y1").unwrap(),
    @uncertainties.ufloat(38.08, 0.11, tag="y2").unwrap(),
    @uncertainties.ufloat(40.96, 0.09, tag="y3").unwrap(),
    @uncertainties.ufloat(44.04, 0.12, tag="y4").unwrap(),
  ]
  let fit = @uncertainties.linear_fit(xs, ys).unwrap()
  let pred_mid = @uncertainties.predict_linear(
    fit,
    @uncertainties.constant(12.0),
  )
  let pred_ext = @uncertainties.predict_linear(
    fit,
    @uncertainties.constant(20.0),
  )
  let cert = @uncertainties.audit_uncertainties([
    g, p_vr, n_glass, pred_mid, pred_ext,
  ])
  println("\n[4] Weighted Linear Regression & Correlated Prediction")
  println("    slope     = \{@uncertainties.format_pm(fit.slope)}")
  println("    intercept = \{@uncertainties.format_pm(fit.intercept)}")
  println("    corr(slope, intercept) = \{fit.corr_slope_intercept}")
  println("    y(12.0) [at x_bar]     = \{@uncertainties.format_pm(pred_mid)}")
  println("    y(20.0) [extrapolated] = \{@uncertainties.format_pm(pred_ext)}")
  println(
    "\nAudit Certificate: certified=\{cert.certified}, sources=\{cert.source_count}, max_var_err=\{cert.max_variance_additivity_error}",
  )
}
