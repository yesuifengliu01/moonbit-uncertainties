///|
const TWO_OVER_SQRT_PI : Double = 1.12837916709551257390

///|
const SQRT_PI : Double = 1.77245385090551602730

///|
const HALF_LN_2PI : Double = 0.91893853320467274178

///|
const LN_10 : Double = 2.30258509299404568402

///|
const LN_2 : Double = 0.69314718055994530942

///|
const DEG_PER_RAD : Double = 57.29577951308232087680

///|
const RAD_PER_DEG : Double = 0.01745329251994329577

///|
/// High-precision pure MoonBit scalar error function $\operatorname{erf}(x)$
/// (positive power series for $|x| < 1.5$, Modified Lentz continued fraction for $|x| \ge 1.5$).
pub fn erf_f64(x : Double) -> Double {
  if x.is_nan() {
    return x
  }
  if x == 0.0 {
    return 0.0
  }
  let a = x.abs()
  let res = if a < 1.5 {
    let a2 = a * a
    let mut term = a
    let mut sum = a
    for k in 1..<80 {
      term = term * (2.0 * a2) / (2 * k + 1).to_double()
      sum += term
      if term <= sum * 1.0e-17 {
        break
      }
    }
    TWO_OVER_SQRT_PI * @math.exp(-a2) * sum
  } else {
    1.0 - erfc_pos_cf(a)
  }
  if x < 0.0 {
    -res
  } else {
    res
  }
}

///|
fn erfc_pos_cf(a : Double) -> Double {
  if a > 27.5 {
    return 0.0
  }
  // Modified Lentz algorithm for erfc(a) = exp(-a^2) / (sqrt(pi) * f)
  // where f = a + (1/2)/(a + 1/(a + (3/2)/(a + ...)))
  let tiny = 1.0e-300
  let mut f = a
  let mut c = f
  let mut d = 0.0
  for k in 1..<250 {
    let ak = 0.5 * k.to_double()
    d = a + ak * d
    if d.abs() < tiny {
      d = tiny
    }
    d = 1.0 / d
    c = a + ak / c
    if c.abs() < tiny {
      c = tiny
    }
    let delta = c * d
    f *= delta
    if (delta - 1.0).abs() < 1.0e-16 {
      break
    }
  }
  @math.exp(-(a * a)) / (SQRT_PI * f)
}

///|
/// High-precision pure MoonBit complementary error function $\operatorname{erfc}(x) = 1 - \operatorname{erf}(x)$.
pub fn erfc_f64(x : Double) -> Double {
  if x.is_nan() {
    return x
  }
  if x == 0.0 {
    return 1.0
  }
  let a = x.abs()
  let erfc_pos = if a < 1.5 { 1.0 - erf_f64(a) } else { erfc_pos_cf(a) }
  if x < 0.0 {
    2.0 - erfc_pos
  } else {
    erfc_pos
  }
}

///|
fn is_nonpositive_integer(x : Double) -> Bool {
  x <= 0.0 && x == @math.floor(x)
}

///|
/// Lanczos (g = 7, N = 9) log-gamma for z >= 0.5.
fn lgamma_pos_lanczos(z : Double) -> Double {
  let zp = z - 1.0
  let a = 0.99999999999980993 +
    676.5203681218851 / (zp + 1.0) -
    1259.1392167224028 / (zp + 2.0) +
    771.32342877765313 / (zp + 3.0) -
    176.61502916214059 / (zp + 4.0) +
    12.507343278686905 / (zp + 5.0) -
    0.13857109526572012 / (zp + 6.0) +
    9.9843695780195716e-6 / (zp + 7.0) +
    1.5056327351493116e-7 / (zp + 8.0)
  let t = zp + 7.5
  HALF_LN_2PI + (zp + 0.5) * @math.ln(t) - t + @math.ln(a)
}

///|
/// High-precision pure MoonBit log-gamma $\ln |\Gamma(x)|$ (Lanczos g=7, N=9 + Euler reflection).
pub fn lgamma_f64(x : Double) -> Result[Double, UncertaintyError] {
  if !x.is_finite() {
    return Err(NonFiniteValue("lgamma input must be finite"))
  }
  if is_nonpositive_integer(x) {
    return Err(DomainError("lgamma", "pole at non-positive integer \{x}"))
  }
  if x >= 0.5 {
    Ok(lgamma_pos_lanczos(x))
  } else {
    let r = x - @math.floor(x)
    let sin_abs = @math.sin(@math.PI * r).abs()
    if sin_abs == 0.0 {
      return Err(DomainError("lgamma", "pole at non-positive integer \{x}"))
    }
    Ok(@math.ln(@math.PI) - @math.ln(sin_abs) - lgamma_pos_lanczos(1.0 - x))
  }
}

///|
/// High-precision pure MoonBit Euler Gamma function $\Gamma(x)$.
pub fn gamma_f64(x : Double) -> Result[Double, UncertaintyError] {
  if !x.is_finite() {
    return Err(NonFiniteValue("gamma input must be finite"))
  }
  if is_nonpositive_integer(x) {
    return Err(DomainError("gamma", "pole at non-positive integer \{x}"))
  }
  if x >= 0.5 {
    let lg = lgamma_pos_lanczos(x)
    let val = @math.exp(lg)
    if !val.is_finite() {
      return Err(NonFiniteValue("gamma overflowed at x = \{x}"))
    }
    Ok(val)
  } else {
    let fl = @math.floor(x)
    let r = x - fl
    let sin_mag = @math.sin(@math.PI * r)
    if sin_mag == 0.0 {
      return Err(DomainError("gamma", "pole at non-positive integer \{x}"))
    }
    // Sign of sin(pi * x): positive when floor(x) is even, negative when odd
    let is_even = (fl - 2.0 * @math.floor(fl * 0.5)).abs() < 0.5
    let sign = if is_even { 1.0 } else { -1.0 }
    let log_abs = @math.ln(@math.PI) -
      @math.ln(sin_mag) -
      lgamma_pos_lanczos(1.0 - x)
    let val = sign * @math.exp(log_abs)
    if !val.is_finite() {
      return Err(NonFiniteValue("gamma overflowed at x = \{x}"))
    }
    Ok(val)
  }
}

///|
/// High-precision pure MoonBit digamma function $\psi(x) = \Gamma'(x) / \Gamma(x)$
/// used for exact analytical derivatives of `gamma` and `lgamma`.
pub fn digamma_f64(x : Double) -> Result[Double, UncertaintyError] {
  if !x.is_finite() {
    return Err(NonFiniteValue("digamma input must be finite"))
  }
  if is_nonpositive_integer(x) {
    return Err(DomainError("digamma", "pole at non-positive integer \{x}"))
  }
  let mut result = 0.0
  let mut cur = x
  if cur < 0.5 {
    // Reflection: psi(x) = psi(1 - x) - pi * cot(pi * x)
    let r = cur - @math.floor(cur)
    let cot_pi_x = @math.cos(@math.PI * r) / @math.sin(@math.PI * r)
    result -= @math.PI * cot_pi_x
    cur = 1.0 - cur
  }
  // Recurrence shift up to cur >= 10.0 for full double-precision Bernoulli expansion
  while cur < 10.0 {
    result -= 1.0 / cur
    cur += 1.0
  }
  let inv = 1.0 / cur
  let inv2 = inv * inv
  let asym = @math.ln(cur) -
    0.5 * inv -
    inv2 *
    (
      1.0 / 12.0 -
      inv2 *
      (
        1.0 / 120.0 -
        inv2 *
        (
          1.0 / 252.0 -
          inv2 *
          (
            1.0 / 240.0 -
            inv2 * (1.0 / 132.0 - inv2 * (691.0 / 32760.0 - inv2 / 12.0))
          )
        )
      )
    )
  Ok(result + asym)
}

///|
/// Square root $\sqrt{x}$ with analytical derivative $1 / (2\sqrt{x})$.
/// Returns `Err(DomainError)` for $x < 0$ and `Err(DerivativeSingularity)` at $x = 0$
/// when `x` carries uncertainty.
pub fn sqrt(x : UFloat) -> Result[UFloat, UncertaintyError] {
  let v = x.nominal
  if v < 0.0 {
    return Err(DomainError("sqrt", "input must be >= 0, got \{v}"))
  }
  if v == 0.0 {
    if x.terms.is_empty() {
      return Ok(constant(0.0))
    }
    return Err(
      DerivativeSingularity(
        "sqrt", 0.0, "derivative 1/(2*sqrt(x)) diverges at x = 0",
      ),
    )
  }
  let s = v.sqrt()
  Ok(apply_unary(x, s, 0.5 / s))
}

///|
/// Exponential $e^x$ with analytical derivative $e^x$.
pub fn exp(x : UFloat) -> UFloat {
  let e = @math.exp(x.nominal)
  apply_unary(x, e, e)
}

///|
/// Accurate $e^x - 1$ for small $|x|$ with analytical derivative $e^x$.
pub fn expm1(x : UFloat) -> UFloat {
  apply_unary(x, @math.expm1(x.nominal), @math.exp(x.nominal))
}

///|
/// Natural logarithm $\ln(x)$ with analytical derivative $1 / x$.
/// Returns `Err(DomainError)` for $x \le 0$.
pub fn log(x : UFloat) -> Result[UFloat, UncertaintyError] {
  let v = x.nominal
  if v <= 0.0 {
    return Err(DomainError("log", "input must be > 0, got \{v}"))
  }
  Ok(apply_unary(x, @math.ln(v), 1.0 / v))
}

///|
/// Logarithm $\log_b(x)$ with uncertain argument `x` and uncertain `base`,
/// matching 2-argument `umath.log(x, base)`.
pub fn log_base(x : UFloat, base : UFloat) -> Result[UFloat, UncertaintyError] {
  let xv = x.nominal
  let bv = base.nominal
  if xv <= 0.0 {
    return Err(DomainError("log_base", "argument x must be > 0, got \{xv}"))
  }
  if bv <= 0.0 || bv == 1.0 {
    return Err(DomainError("log_base", "base must be > 0 and != 1, got \{bv}"))
  }
  let lnx = @math.ln(xv)
  let lnb = @math.ln(bv)
  let val = lnx / lnb
  let df_dx = 1.0 / (xv * lnb)
  let df_db = -val / (bv * lnb)
  Ok(apply_binary(x, base, val, df_dx, df_db))
}

///|
/// Base-10 logarithm $\log_{10}(x)$ with analytical derivative $1 / (x \ln 10)$.
pub fn log10(x : UFloat) -> Result[UFloat, UncertaintyError] {
  let v = x.nominal
  if v <= 0.0 {
    return Err(DomainError("log10", "input must be > 0, got \{v}"))
  }
  Ok(apply_unary(x, @math.log10(v), 1.0 / (v * LN_10)))
}

///|
/// Base-2 logarithm $\log_2(x)$ with analytical derivative $1 / (x \ln 2)$.
pub fn log2(x : UFloat) -> Result[UFloat, UncertaintyError] {
  let v = x.nominal
  if v <= 0.0 {
    return Err(DomainError("log2", "input must be > 0, got \{v}"))
  }
  Ok(apply_unary(x, @math.log2(v), 1.0 / (v * LN_2)))
}

///|
/// Accurate $\ln(1 + x)$ with analytical derivative $1 / (1 + x)$.
pub fn log1p(x : UFloat) -> Result[UFloat, UncertaintyError] {
  let v = x.nominal
  if v <= -1.0 {
    return Err(DomainError("log1p", "input must be > -1, got \{v}"))
  }
  Ok(apply_unary(x, @math.ln_1p(v), 1.0 / (1.0 + v)))
}

///|
/// Sine $\sin(x)$ with analytical derivative $\cos(x)$.
pub fn sin(x : UFloat) -> UFloat {
  apply_unary(x, @math.sin(x.nominal), @math.cos(x.nominal))
}

///|
/// Cosine $\cos(x)$ with analytical derivative $-\sin(x)$.
pub fn cos(x : UFloat) -> UFloat {
  apply_unary(x, @math.cos(x.nominal), -@math.sin(x.nominal))
}

///|
/// Tangent $\tan(x)$ with analytical derivative $1 + \tan^2(x) = \sec^2(x)$.
/// Returns `Err(DomainError)` near odd multiples of $\pi / 2$.
pub fn tan(x : UFloat) -> Result[UFloat, UncertaintyError] {
  let c = @math.cos(x.nominal)
  if c.abs() < 1.0e-15 {
    return Err(
      DomainError("tan", "pole near odd multiple of pi/2 (cos(x) = \{c})"),
    )
  }
  let t = @math.tan(x.nominal)
  Ok(apply_unary(x, t, 1.0 + t * t))
}

///|
/// Arcsine $\arcsin(x)$ with analytical derivative $1 / \sqrt{1 - x^2}$.
/// Returns `Err(DomainError)` for $|x| > 1$ and `Err(DerivativeSingularity)` for $|x| = 1$ with uncertainty.
pub fn asin(x : UFloat) -> Result[UFloat, UncertaintyError] {
  let v = x.nominal
  if v < -1.0 || v > 1.0 {
    return Err(DomainError("asin", "input must be in [-1, 1], got \{v}"))
  }
  if v == 1.0 || v == -1.0 {
    if x.terms.is_empty() {
      return Ok(constant(@math.asin(v)))
    }
    return Err(
      DerivativeSingularity(
        "asin", v, "derivative 1/sqrt(1 - x^2) diverges at |x| = 1",
      ),
    )
  }
  Ok(apply_unary(x, @math.asin(v), 1.0 / (1.0 - v * v).sqrt()))
}

///|
/// Arccosine $\arccos(x)$ with analytical derivative $-1 / \sqrt{1 - x^2}$.
pub fn acos(x : UFloat) -> Result[UFloat, UncertaintyError] {
  let v = x.nominal
  if v < -1.0 || v > 1.0 {
    return Err(DomainError("acos", "input must be in [-1, 1], got \{v}"))
  }
  if v == 1.0 || v == -1.0 {
    if x.terms.is_empty() {
      return Ok(constant(@math.acos(v)))
    }
    return Err(
      DerivativeSingularity(
        "acos", v, "derivative -1/sqrt(1 - x^2) diverges at |x| = 1",
      ),
    )
  }
  Ok(apply_unary(x, @math.acos(v), -1.0 / (1.0 - v * v).sqrt()))
}

///|
/// Arctangent $\arctan(x)$ with analytical derivative $1 / (1 + x^2)$.
pub fn atan(x : UFloat) -> UFloat {
  let v = x.nominal
  apply_unary(x, @math.atan(v), 1.0 / (1.0 + v * v))
}

///|
/// Two-argument arctangent $\operatorname{atan2}(y, x)$ with analytical partials
/// $\partial_y = x / (x^2 + y^2)$ and $\partial_x = -y / (x^2 + y^2)$.
pub fn atan2(y : UFloat, x : UFloat) -> Result[UFloat, UncertaintyError] {
  let yv = y.nominal
  let xv = x.nominal
  if xv == 0.0 && yv == 0.0 {
    if x.terms.is_empty() && y.terms.is_empty() {
      return Ok(constant(0.0))
    }
    return Err(
      DerivativeSingularity(
        "atan2", 0.0, "partial derivatives of atan2(y, x) diverge at (0, 0)",
      ),
    )
  }
  // Overflow-safe scaling by m = max(|x|, |y|)
  let m = xv.abs().max(yv.abs())
  let xs = xv / m
  let ys = yv / m
  let denom = (xs * xs + ys * ys) * m
  let df_dy = xs / denom
  let df_dx = -ys / denom
  Ok(apply_binary(y, x, @math.atan2(yv, xv), df_dy, df_dx))
}

///|
/// Hyperbolic sine $\sinh(x)$ with analytical derivative $\cosh(x)$.
pub fn sinh(x : UFloat) -> UFloat {
  apply_unary(x, @math.sinh(x.nominal), @math.cosh(x.nominal))
}

///|
/// Hyperbolic cosine $\cosh(x)$ with analytical derivative $\sinh(x)$.
pub fn cosh(x : UFloat) -> UFloat {
  apply_unary(x, @math.cosh(x.nominal), @math.sinh(x.nominal))
}

///|
/// Hyperbolic tangent $\tanh(x)$ with analytical derivative $1 - \tanh^2(x)$.
pub fn tanh(x : UFloat) -> UFloat {
  let t = @math.tanh(x.nominal)
  apply_unary(x, t, 1.0 - t * t)
}

///|
/// Inverse hyperbolic sine $\operatorname{asinh}(x)$ with analytical derivative $1 / \sqrt{1 + x^2}$.
pub fn asinh(x : UFloat) -> UFloat {
  let v = x.nominal
  apply_unary(x, @math.asinh(v), 1.0 / @math.hypot(1.0, v))
}

///|
/// Inverse hyperbolic cosine $\operatorname{acosh}(x)$ with analytical derivative $1 / \sqrt{x^2 - 1}$.
pub fn acosh(x : UFloat) -> Result[UFloat, UncertaintyError] {
  let v = x.nominal
  if v < 1.0 {
    return Err(DomainError("acosh", "input must be >= 1, got \{v}"))
  }
  if v == 1.0 {
    if x.terms.is_empty() {
      return Ok(constant(0.0))
    }
    return Err(
      DerivativeSingularity(
        "acosh", 1.0, "derivative 1/sqrt(x^2 - 1) diverges at x = 1",
      ),
    )
  }
  Ok(apply_unary(x, @math.acosh(v), 1.0 / ((v - 1.0) * (v + 1.0)).sqrt()))
}

///|
/// Inverse hyperbolic tangent $\operatorname{atanh}(x)$ with analytical derivative $1 / (1 - x^2)$.
pub fn atanh(x : UFloat) -> Result[UFloat, UncertaintyError] {
  let v = x.nominal
  if v <= -1.0 || v >= 1.0 {
    return Err(
      DomainError("atanh", "input must be strictly in (-1, 1), got \{v}"),
    )
  }
  Ok(apply_unary(x, @math.atanh(v), 1.0 / (1.0 - v * v)))
}

///|
/// Euclidean hypotenuse $\sqrt{x^2 + y^2}$ with analytical partials $x/h, y/h$.
pub fn hypot(x : UFloat, y : UFloat) -> Result[UFloat, UncertaintyError] {
  let xv = x.nominal
  let yv = y.nominal
  let h = @math.hypot(xv, yv)
  if h == 0.0 {
    if x.terms.is_empty() && y.terms.is_empty() {
      return Ok(constant(0.0))
    }
    return Err(
      DerivativeSingularity(
        "hypot", 0.0, "gradient of hypot(x, y) is undefined at (0, 0)",
      ),
    )
  }
  Ok(apply_binary(x, y, h, xv / h, yv / h))
}

///|
/// Multi-dimensional Euclidean norm $\sqrt{\sum_i x_i^2}$ with analytical partials $x_i / h$.
pub fn hypot_n(xs : Array[UFloat]) -> Result[UFloat, UncertaintyError] {
  if xs.is_empty() {
    return Ok(constant(0.0))
  }
  let mut max_abs = 0.0
  let mut has_uncert = false
  for x in xs {
    let a = x.nominal.abs()
    if a > max_abs {
      max_abs = a
    }
    if !x.terms.is_empty() {
      has_uncert = true
    }
  }
  if max_abs == 0.0 {
    if !has_uncert {
      return Ok(constant(0.0))
    }
    return Err(
      DerivativeSingularity(
        "hypot_n", 0.0, "gradient of Euclidean norm is undefined at the origin",
      ),
    )
  }
  let mut sum_sq = 0.0
  for x in xs {
    let s = x.nominal / max_abs
    sum_sq += s * s
  }
  let h = max_abs * sum_sq.sqrt()
  let partials : Array[Double] = Array::makei(xs.length(), fn(i) {
    xs[i].nominal / h
  })
  apply_nary(xs, h, partials)
}

///|
/// Absolute value $|x|$ with analytical derivative `+1` for $x \ge 0$ and `-1` for $x < 0$
/// (matching `lmfit/uncertainties.umath.fabs`).
pub fn fabs(x : UFloat) -> UFloat {
  let v = x.nominal
  let d = if v >= 0.0 { 1.0 } else { -1.0 }
  apply_unary(x, v.abs(), d)
}

///|
/// Convert radians to degrees with exact scaling derivative $180 / \pi$.
pub fn degrees(x : UFloat) -> UFloat {
  apply_unary(x, x.nominal * DEG_PER_RAD, DEG_PER_RAD)
}

///|
/// Convert degrees to radians with exact scaling derivative $\pi / 180$.
pub fn radians(x : UFloat) -> UFloat {
  apply_unary(x, x.nominal * RAD_PER_DEG, RAD_PER_DEG)
}

///|
/// Error function $\operatorname{erf}(x)$ with analytical derivative $\frac{2}{\sqrt{\pi}} e^{-x^2}$.
pub fn erf(x : UFloat) -> UFloat {
  let v = x.nominal
  apply_unary(x, erf_f64(v), TWO_OVER_SQRT_PI * @math.exp(-(v * v)))
}

///|
/// Complementary error function $\operatorname{erfc}(x)$ with analytical derivative $-\frac{2}{\sqrt{\pi}} e^{-x^2}$.
pub fn erfc(x : UFloat) -> UFloat {
  let v = x.nominal
  apply_unary(x, erfc_f64(v), -TWO_OVER_SQRT_PI * @math.exp(-(v * v)))
}

///|
/// Euler Gamma function $\Gamma(x)$ with exact analytical derivative $\Gamma(x)\psi(x)$.
pub fn gamma(x : UFloat) -> Result[UFloat, UncertaintyError] {
  let v = x.nominal
  let g = match gamma_f64(v) {
    Ok(val) => val
    Err(e) => return Err(e)
  }
  let psi = match digamma_f64(v) {
    Ok(val) => val
    Err(e) => return Err(e)
  }
  let d = g * psi
  if !d.is_finite() {
    return Err(NonFiniteValue("gamma derivative overflowed at x = \{v}"))
  }
  Ok(apply_unary(x, g, d))
}

///|
/// Log-Gamma function $\ln|\Gamma(x)|$ with exact analytical derivative $\psi(x)$ (digamma).
pub fn lgamma(x : UFloat) -> Result[UFloat, UncertaintyError] {
  let v = x.nominal
  let lg = match lgamma_f64(v) {
    Ok(val) => val
    Err(e) => return Err(e)
  }
  let psi = match digamma_f64(v) {
    Ok(val) => val
    Err(e) => return Err(e)
  }
  Ok(apply_unary(x, lg, psi))
}
