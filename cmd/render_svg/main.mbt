///|
fn main {
  // 4-source precision pendulum measurement with finite-amplitude and buoyancy corrections:
  // g = 4*pi^2 * L / T^2 * (1 + theta0^2 / 16) * (1 + rho_air / rho_bob)
  let length = @uncertainties.ufloat_fromstr("1.0000(15)", tag="length_meter").unwrap()
  let period = @uncertainties.ufloat_fromstr(
    "2.0060(45)",
    tag="stopwatch_period",
  ).unwrap()
  let theta0 = @uncertainties.ufloat_fromstr("0.15(3)", tag="release_angle").unwrap()
  let buoy = @uncertainties.ufloat(1.5e-4, 3.0e-5, tag="air_buoyancy").unwrap()
  let four_pi2 = 4.0 * @math.PI * @math.PI
  let amp_corr = theta0
    .pow_const(2.0)
    .unwrap()
    .div_scalar(16.0)
    .unwrap()
    .add_scalar(1.0)
  let buoy_corr = buoy.add_scalar(1.0)
  let g = length.mul_scalar(four_pi2) /
    period.pow_const(2.0).unwrap() *
    amp_corr *
    buoy_corr
  println(
    @uncertainties.render_error_budget_svg(
      "Precision Pendulum Gravity g (m/s^2)", g,
    ),
  )
}
