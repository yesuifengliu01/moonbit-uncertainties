///|
fn assert_fmt_close(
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
test "ufloat_fromstr parses all standard scientific formats accurately" {
  // Basic +/- and ±
  let a = @uncertainties.ufloat_fromstr("1.23+/-0.04").unwrap()
  assert_fmt_close(a.nominal_value(), 1.23, 1.0e-15)
  assert_fmt_close(a.std_dev(), 0.04, 1.0e-15)

  let b = @uncertainties.ufloat_fromstr("  1.23 ± 0.04  ").unwrap()
  assert_fmt_close(b.nominal_value(), 1.23, 1.0e-15)
  assert_fmt_close(b.std_dev(), 0.04, 1.0e-15)

  // Factored exponent
  let c = @uncertainties.ufloat_fromstr("(1.23+/-0.04)e-5").unwrap()
  assert_fmt_close(c.nominal_value(), 1.23e-5, 1.0e-20)
  assert_fmt_close(c.std_dev(), 0.04e-5, 1.0e-20)

  let c_uni = @uncertainties.ufloat_fromstr("(1.23 ± 0.04) × 10⁻⁵").unwrap()
  assert_fmt_close(c_uni.nominal_value(), 1.23e-5, 1.0e-20)
  assert_fmt_close(c_uni.std_dev(), 0.04e-5, 1.0e-20)

  // Shorthand parentheses
  let d = @uncertainties.ufloat_fromstr("1.23(4)").unwrap()
  assert_fmt_close(d.nominal_value(), 1.23, 1.0e-15)
  assert_fmt_close(d.std_dev(), 0.04, 1.0e-15)

  let e = @uncertainties.ufloat_fromstr("1.23(4)e-5").unwrap()
  assert_fmt_close(e.nominal_value(), 1.23e-5, 1.0e-20)
  assert_fmt_close(e.std_dev(), 4.0e-7, 1.0e-20)

  let f = @uncertainties.ufloat_fromstr("-0.00123(45)").unwrap()
  assert_fmt_close(f.nominal_value(), -0.00123, 1.0e-16)
  assert_fmt_close(f.std_dev(), 0.00045, 1.0e-16)

  // Explicit decimal in parens (72.1(2.2) = 72.1 +/- 2.2)
  let g = @uncertainties.ufloat_fromstr("72.1(2.2)").unwrap()
  assert_fmt_close(g.nominal_value(), 72.1, 1.0e-14)
  assert_fmt_close(g.std_dev(), 2.2, 1.0e-14)

  // Multi-digit integer uncertainty overflowing decimal part (12.34(142) = 12.34 +/- 1.42)
  let h = @uncertainties.ufloat_fromstr("12.34(142)").unwrap()
  assert_fmt_close(h.nominal_value(), 12.34, 1.0e-14)
  assert_fmt_close(h.std_dev(), 1.42, 1.0e-14)

  // Percentage uncertainty
  let p1 = @uncertainties.ufloat_fromstr("38.5 +- 10%").unwrap()
  assert_fmt_close(p1.nominal_value(), 38.5, 1.0e-14)
  assert_fmt_close(p1.std_dev(), 3.85, 1.0e-14)

  let p2 = @uncertainties.ufloat_fromstr("2.0e5 (±5%)").unwrap()
  assert_fmt_close(p2.nominal_value(), 2.0e5, 1.0e-10)
  assert_fmt_close(p2.std_dev(), 1.0e4, 1.0e-10)

  // Plain number: zero error by default, 1-ULP when implicit_last_digit=true
  let z = @uncertainties.ufloat_fromstr("1.23").unwrap()
  assert_fmt_close(z.nominal_value(), 1.23, 1.0e-15)
  assert_eq(z.std_dev(), 0.0)

  let z_imp = @uncertainties.ufloat_fromstr("1.23", implicit_last_digit=true).unwrap()
  assert_fmt_close(z_imp.nominal_value(), 1.23, 1.0e-15)
  assert_fmt_close(z_imp.std_dev(), 0.01, 1.0e-15)
}

///|
test "ufloat_fromstr rejects malformed syntax strictly" {
  let bad_inputs = [
    "", "   ", "abc", "1.23+/-", "+/-0.04", "1.23+/-0.04+/-0.01", "1.23+/- -0.04",
    "1.23(-4)", "1.23()", "(1.23+/-0.04", "1.23(4", "1.23(4))", "1.23(4)e", "1.2.3(4)",
    "1.23(4)junk",
  ]
  for s in bad_inputs {
    assert_true(
      @uncertainties.ufloat_fromstr(s) is Err(ParseError(_)),
      msg="expected ParseError for '\{s}'",
    )
  }
}

///|
test "PDG precision rule and format_pm / format_short / format_latex round-trips" {
  // PDG thresholds: <=354 -> 2 sig figs; 355..949 -> 1 sig fig; >=950 -> round up with 2 sig figs
  assert_eq(@uncertainties.pdg_precision(0.025).0, 2)
  assert_eq(@uncertainties.pdg_precision(0.0354).0, 2)
  assert_eq(@uncertainties.pdg_precision(0.0355).0, 1)
  assert_eq(@uncertainties.pdg_precision(0.04).0, 1)
  assert_eq(@uncertainties.pdg_precision(0.0949).0, 1)
  let (sig96, eff96) = @uncertainties.pdg_precision(0.096)
  assert_eq(sig96, 2)
  assert_fmt_close(eff96, 0.10, 1.0e-15)

  // Standard fixed-point formatting
  let u1 = @uncertainties.ufloat(1.23, 0.04).unwrap()
  assert_eq(@uncertainties.format_pm(u1), "1.23 +/- 0.04")
  assert_eq(@uncertainties.format_pm_unicode(u1), "1.23 ± 0.04")
  assert_eq(@uncertainties.format_short(u1), "1.23(4)")
  assert_eq(@uncertainties.format_latex(u1), "1.23 \\pm 0.04")

  // PDG 2-digit rule for 0.025
  let u2 = @uncertainties.ufloat(1.234, 0.025).unwrap()
  assert_eq(@uncertainties.format_pm(u2), "1.234 +/- 0.025")
  assert_eq(@uncertainties.format_short(u2), "1.234(25)")

  // Scientific notation (auto for 10^-5)
  let u3 = @uncertainties.ufloat(1.23e-5, 0.04e-5).unwrap()
  assert_eq(@uncertainties.format_pm(u3), "(1.23 +/- 0.04)e-5")
  assert_eq(@uncertainties.format_short(u3), "1.23(4)e-5")
  assert_eq(@uncertainties.format_latex(u3), "(1.23 \\pm 0.04) \\times 10^{-5}")
  assert_eq(@uncertainties.format_pm_unicode(u3), "(1.23 ± 0.04) × 10⁻⁵")

  // Explicit sig_digits override
  assert_eq(@uncertainties.format_pm(u1, sig_digits=2), "1.230 +/- 0.040")
  assert_eq(@uncertainties.format_short(u1, sig_digits=2), "1.230(40)")

  // Zero std_dev
  let z = @uncertainties.constant(1.25)
  assert_eq(@uncertainties.format_pm(z), "1.25 +/- 0")
  assert_eq(@uncertainties.format_short(z), "1.25(0)")

  // Round-trip: format -> ufloat_fromstr
  for u in [u1, u2, u3] {
    let rt_pm = @uncertainties.ufloat_fromstr(@uncertainties.format_pm(u)).unwrap()
    let rt_sh = @uncertainties.ufloat_fromstr(@uncertainties.format_short(u)).unwrap()
    let rt_uni = @uncertainties.ufloat_fromstr(
      @uncertainties.format_pm_unicode(u),
    ).unwrap()
    assert_fmt_close(rt_pm.nominal_value(), u.nominal_value(), 1.0e-12)
    assert_fmt_close(rt_pm.std_dev(), u.std_dev(), 1.0e-12)
    assert_fmt_close(rt_sh.nominal_value(), u.nominal_value(), 1.0e-12)
    assert_fmt_close(rt_sh.std_dev(), u.std_dev(), 1.0e-12)
    assert_fmt_close(rt_uni.nominal_value(), u.nominal_value(), 1.0e-12)
    assert_fmt_close(rt_uni.std_dev(), u.std_dev(), 1.0e-12)
  }
}
