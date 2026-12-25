///|
fn main {
  // Exercise the complete public surface of yesuifengliu/uncertainties as an external module
  let l = @uncertainties.ufloat_fromstr("1.000(2)", tag="meter").unwrap()
  let t = @uncertainties.ufloat_fromstr("2.006 +/- 0.005", tag="timer").unwrap()
  let g = l.mul_scalar(4.0 * @math.PI * @math.PI) / t.pow_const(2.0).unwrap()
  let cancel_sub = (g - g).std_dev()
  let cancel_div = (g / g).std_dev()

  let corr = @uncertainties.correlated_values_norm(
    [(2.0, 0.1), (3.0, 0.2)],
    [[1.0, -0.5], [-0.5, 1.0]],
  ).unwrap()
  let sum_c = corr[0] + corr[1]
  let special = @uncertainties.erf(corr[0]) + @uncertainties.lgamma(corr[1]).unwrap()

  let xs = [1.0, 2.0, 3.0, 4.0]
  let ys = [
    @uncertainties.ufloat(3.1, 0.1).unwrap(),
    @uncertainties.ufloat(5.0, 0.1).unwrap(),
    @uncertainties.ufloat(7.1, 0.1).unwrap(),
    @uncertainties.ufloat(8.9, 0.1).unwrap(),
  ]
  let fit = @uncertainties.linear_fit(xs, ys).unwrap()
  let pred = @uncertainties.predict_linear(fit, @uncertainties.constant(2.5))
  let budget = @uncertainties.build_error_budget("Pendulum g", g)
  let svg = @uncertainties.render_error_budget_svg("Pendulum g", g)
  let cert = @uncertainties.audit_uncertainties([g, sum_c, special, pred])

  let out : Json = {
    "ok": ToJson::to_json(cert.certified),
    "g_nominal": ToJson::to_json(g.nominal_value()),
    "g_std_dev": ToJson::to_json(g.std_dev()),
    "g_short": ToJson::to_json(@uncertainties.format_short(g)),
    "g_latex": ToJson::to_json(@uncertainties.format_latex(g)),
    "cancel_sub_std": ToJson::to_json(cancel_sub),
    "cancel_div_std": ToJson::to_json(cancel_div),
    "corr_sum_std": ToJson::to_json(sum_c.std_dev()),
    "special_nominal": ToJson::to_json(special.nominal_value()),
    "special_std": ToJson::to_json(special.std_dev()),
    "fit_slope_nominal": ToJson::to_json(fit.slope.nominal_value()),
    "pred_std": ToJson::to_json(pred.std_dev()),
    "budget_entries": ToJson::to_json(budget.entries.length()),
    "svg_bytes": ToJson::to_json(svg.length()),
    "certified": ToJson::to_json(cert.certified),
  }
  println(out.stringify())
}
