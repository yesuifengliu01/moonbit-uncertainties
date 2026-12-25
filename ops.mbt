///|
/// Internal helper: apply a unary transformation $y = f(x)$ with analytical derivative $f'(x_0)$.
fn apply_unary(x : UFloat, nom_out : Double, deriv_f : Double) -> UFloat {
  if deriv_f == 0.0 || x.terms.is_empty() {
    return { nominal: nom_out, terms: Map([]), }
  }
  let out : Map[VarId, DerivTerm] = Map([])
  for vid, t in x.terms {
    let d = t.deriv * deriv_f
    if d != 0.0 {
      out[vid] = { source: t.source, deriv: d, }
    }
  }
  { nominal: nom_out, terms: out, }
}

///|
/// Internal helper: apply a binary transformation $z = f(x, y)$ with partial derivatives
/// `df_dx` and `df_dy`.
fn apply_binary(
  x : UFloat,
  y : UFloat,
  nom_out : Double,
  df_dx : Double,
  df_dy : Double,
) -> UFloat {
  let out : Map[VarId, DerivTerm] = Map([])
  if df_dx != 0.0 {
    for vid, tx in x.terms {
      let d = tx.deriv * df_dx
      if d != 0.0 {
        out[vid] = { source: tx.source, deriv: d, }
      }
    }
  }
  if df_dy != 0.0 {
    for vid, ty in y.terms {
      let add_d = ty.deriv * df_dy
      match out.get(vid) {
        Some(prev) => {
          let sum_d = prev.deriv + add_d
          if sum_d == 0.0 {
            out.remove(vid)
          } else {
            out[vid] = { source: prev.source, deriv: sum_d, }
          }
        }
        None =>
          if add_d != 0.0 {
            out[vid] = { source: ty.source, deriv: add_d, }
          }
      }
    }
  }
  { nominal: nom_out, terms: out, }
}

///|
/// Exact affine addition `x + y`.
pub impl Add for UFloat with fn add(self, other) {
  apply_binary(self, other, self.nominal + other.nominal, 1.0, 1.0)
}

///|
/// Exact affine subtraction `x - y`. Satisfies exact cancellation: `(x - x).std_dev() == 0.0`.
pub impl Sub for UFloat with fn sub(self, other) {
  let out : Map[VarId, DerivTerm] = Map([])
  for vid, tx in self.terms {
    match other.terms.get(vid) {
      Some(ty) => {
        let d = tx.deriv - ty.deriv
        if d != 0.0 {
          out[vid] = { source: tx.source, deriv: d, }
        }
      }
      None => out[vid] = tx
    }
  }
  for vid, ty in other.terms {
    if !self.terms.contains(vid) {
      out[vid] = { source: ty.source, deriv: -ty.deriv, }
    }
  }
  { nominal: self.nominal - other.nominal, terms: out, }
}

///|
/// Exact affine negation `-x`.
pub impl Neg for UFloat with fn neg(self) {
  apply_unary(self, -self.nominal, -1.0)
}

///|
/// First-order product `x * y` with derivatives $y \partial x + x \partial y$.
pub impl Mul for UFloat with fn mul(self, other) {
  apply_binary(
    self,
    other,
    self.nominal * other.nominal,
    other.nominal,
    self.nominal,
  )
}

///|
/// First-order quotient `x / y`.
///
/// Uses the overflow-safe exact-cancellation identity
/// $\frac{\partial (x/y)}{\partial v} = \frac{\partial_v x - (x/y)\partial_v y}{y}$
/// so that `x / x` cancels to exact `1.0 +/- 0.0` without intermediate squaring overflow.
pub impl Div for UFloat with fn div(self, other) {
  let ratio = self.nominal / other.nominal
  let inv_y = 1.0 / other.nominal
  let out : Map[VarId, DerivTerm] = Map([])
  for vid, tx in self.terms {
    let dy = match other.terms.get(vid) {
      Some(ty) => ty.deriv
      None => 0.0
    }
    let d = (tx.deriv - ratio * dy) * inv_y
    if d != 0.0 {
      out[vid] = { source: tx.source, deriv: d, }
    }
  }
  for vid, ty in other.terms {
    if !self.terms.contains(vid) {
      let d = -ratio * ty.deriv * inv_y
      if d != 0.0 {
        out[vid] = { source: ty.source, deriv: d, }
      }
    }
  }
  { nominal: ratio, terms: out, }
}

///|
/// Checked division returning `Err(DivisionByZero)` when `other.nominal_value() == 0.0`.
pub fn checked_div(
  num : UFloat,
  den : UFloat,
) -> Result[UFloat, UncertaintyError] {
  if den.nominal == 0.0 {
    return Err(DivisionByZero("denominator nominal value is 0.0"))
  }
  Ok(num / den)
}

///|
/// Scalar addition: `x + c`.
pub fn UFloat::add_scalar(self : UFloat, c : Double) -> UFloat {
  { nominal: self.nominal + c, terms: clone_terms(self.terms), }
}

///|
/// Scalar subtraction: `x - c`.
pub fn UFloat::sub_scalar(self : UFloat, c : Double) -> UFloat {
  { nominal: self.nominal - c, terms: clone_terms(self.terms), }
}

///|
/// Reverse scalar subtraction: `c - x`.
pub fn UFloat::rsub_scalar(self : UFloat, c : Double) -> UFloat {
  apply_unary(self, c - self.nominal, -1.0)
}

///|
/// Scalar multiplication: `x * c`.
pub fn UFloat::mul_scalar(self : UFloat, c : Double) -> UFloat {
  apply_unary(self, self.nominal * c, c)
}

///|
/// Scalar division: `x / c` with zero-denominator check.
pub fn UFloat::div_scalar(
  self : UFloat,
  c : Double,
) -> Result[UFloat, UncertaintyError] {
  if c == 0.0 {
    return Err(DivisionByZero("scalar divisor is 0.0"))
  }
  Ok(apply_unary(self, self.nominal / c, 1.0 / c))
}

///|
/// Reverse scalar division: `c / x` with zero-denominator check.
pub fn UFloat::rdiv_scalar(
  self : UFloat,
  c : Double,
) -> Result[UFloat, UncertaintyError] {
  if self.nominal == 0.0 {
    return Err(DivisionByZero("denominator nominal value is 0.0"))
  }
  let q = c / self.nominal
  Ok(apply_unary(self, q, -q / self.nominal))
}

///|
/// Raise a `UFloat` to a constant real exponent $x^p$ with exact analytical derivative
/// $p x^{p-1}$ and strict domain/singularity diagnostics.
pub fn pow_const(
  base : UFloat,
  exp : Double,
) -> Result[UFloat, UncertaintyError] {
  if !exp.is_finite() {
    return Err(NonFiniteValue("exponent must be finite"))
  }
  let x = base.nominal
  if exp == 0.0 {
    return Ok(constant(1.0))
  }
  if exp == 1.0 {
    return Ok({ nominal: x, terms: clone_terms(base.terms), })
  }
  let is_int = exp == @math.floor(exp)
  if x < 0.0 && !is_int {
    return Err(
      DomainError(
        "pow_const",
        "negative base \{x} raised to non-integer exponent \{exp}",
      ),
    )
  }
  if x == 0.0 {
    if exp < 0.0 {
      return Err(
        DomainError("pow_const", "zero base raised to negative exponent \{exp}"),
      )
    }
    if base.terms.is_empty() {
      return Ok(constant(0.0))
    }
    if exp < 1.0 {
      return Err(
        DerivativeSingularity(
          "pow_const", 0.0, "derivative p*x^(p-1) diverges at x = 0 for 0 < p < 1",
        ),
      )
    }
    // exp >= 1.0: for exp == 1 handled above; for exp > 1 derivative at 0 is 0
    return Ok(constant(0.0))
  }
  let nom = @math.pow(x, exp)
  if !nom.is_finite() {
    return Err(NonFiniteValue("pow_const overflowed to non-finite value"))
  }
  let deriv = exp * @math.pow(x, exp - 1.0)
  if !deriv.is_finite() {
    return Err(
      DerivativeSingularity(
        "pow_const", x, "derivative overflowed to non-finite value",
      ),
    )
  }
  Ok(apply_unary(base, nom, deriv))
}

///|
/// Raise a `UFloat` base to a `UFloat` exponent $x^y$ with analytical partial derivatives
/// $\partial_x (x^y) = y x^{y-1}$ and $\partial_y (x^y) = x^y \ln(x)$.
pub fn pow(base : UFloat, exp : UFloat) -> Result[UFloat, UncertaintyError] {
  if exp.terms.is_empty() {
    return pow_const(base, exp.nominal)
  }
  let x = base.nominal
  let y = exp.nominal
  let is_int = y == @math.floor(y)
  if x < 0.0 {
    return Err(
      DomainError(
        "pow",
        "negative base \{x} with uncertain exponent has undefined real log(base)",
      ),
    )
  }
  if x == 0.0 {
    if y <= 0.0 {
      return Err(
        DomainError("pow", "zero base raised to non-positive exponent \{y}"),
      )
    }
    if !base.terms.is_empty() && y < 1.0 {
      return Err(
        DerivativeSingularity(
          "pow", 0.0, "derivative with respect to base diverges at x = 0 for 0 < y < 1",
        ),
      )
    }
    // At x == 0, y > 0: d/dy (0^y) = 0, d/dx (x^y) = 0 for y > 1 or 1 for y == 1
    let dx = if y == 1.0 { 1.0 } else { 0.0 }
    return Ok(apply_binary(base, exp, 0.0, dx, 0.0))
  }
  if x < 0.0 && !is_int {
    return Err(DomainError("pow", "negative base with non-integer exponent"))
  }
  let nom = @math.pow(x, y)
  if !nom.is_finite() {
    return Err(NonFiniteValue("pow overflowed to non-finite value"))
  }
  let df_dx = if y == 0.0 { 0.0 } else { y * @math.pow(x, y - 1.0) }
  let df_dy = nom * @math.ln(x)
  if !df_dx.is_finite() || !df_dy.is_finite() {
    return Err(
      DerivativeSingularity(
        "pow", x, "partial derivative overflowed to non-finite value",
      ),
    )
  }
  Ok(apply_binary(base, exp, nom, df_dx, df_dy))
}

///|
/// Method alias for `pow_const`.
pub fn UFloat::pow_const(
  self : UFloat,
  exp : Double,
) -> Result[UFloat, UncertaintyError] {
  pow_const(self, exp)
}

///|
/// Method alias for `pow`.
pub fn UFloat::pow(
  self : UFloat,
  exp : UFloat,
) -> Result[UFloat, UncertaintyError] {
  pow(self, exp)
}

///|
/// Combine an array of `UFloat` inputs using known nominal output `f_val` and exact
/// partial derivatives `partials[i] = df / d(args[i])`.
pub fn apply_nary(
  args : Array[UFloat],
  f_val : Double,
  partials : Array[Double],
) -> Result[UFloat, UncertaintyError] {
  if args.length() != partials.length() {
    return Err(
      DimensionMismatch(
        "args length \{args.length()} != partials length \{partials.length()}",
      ),
    )
  }
  if !f_val.is_finite() {
    return Err(NonFiniteValue("wrapped function returned non-finite value"))
  }
  let out : Map[VarId, DerivTerm] = Map([])
  for i in 0..<args.length() {
    let df_di = partials[i]
    if !df_di.is_finite() {
      return Err(
        NonFiniteValue("partial derivative at index \{i} is non-finite"),
      )
    }
    if df_di == 0.0 {
      continue
    }
    for vid, t in args[i].terms {
      let contrib = t.deriv * df_di
      match out.get(vid) {
        Some(prev) => {
          let sum_d = prev.deriv + contrib
          if sum_d == 0.0 {
            out.remove(vid)
          } else {
            out[vid] = { source: prev.source, deriv: sum_d, }
          }
        }
        None =>
          if contrib != 0.0 {
            out[vid] = { source: t.source, deriv: contrib, }
          }
      }
    }
  }
  Ok({ nominal: f_val, terms: out, })
}

///|
/// Lift an arbitrary black-box function $f : \mathbb{R}^k \to \mathbb{R}$ to operate on
/// `Array[UFloat]`, computing partial derivatives via 4th-order Richardson-extrapolated
/// central finite differences (or simple central difference when an explicit `step` is given).
///
/// Matches `uncertainties.wrap(f)`.
pub fn wrap_func(
  f : (Array[Double]) -> Double,
  args : Array[UFloat],
  step? : Double,
) -> Result[UFloat, UncertaintyError] {
  let k = args.length()
  let x0 : Array[Double] = Array::makei(k, fn(i) { args[i].nominal })
  let f0 = f(x0)
  if !f0.is_finite() {
    return Err(NonFiniteValue("wrapped function evaluated to non-finite value"))
  }
  let partials : Array[Double] = Array::make(k, 0.0)
  for i in 0..<k {
    if args[i].terms.is_empty() {
      partials[i] = 0.0
      continue
    }
    let scale = 1.0.max(x0[i].abs())
    match step {
      Some(h_in) => {
        if !h_in.is_finite() || h_in <= 0.0 {
          return Err(
            DomainError("wrap_func", "finite-difference step must be > 0"),
          )
        }
        let h = h_in * scale
        let xp = x0.copy()
        let xm = x0.copy()
        xp[i] = x0[i] + h
        xm[i] = x0[i] - h
        let fp = f(xp)
        let fm = f(xm)
        if !fp.is_finite() || !fm.is_finite() {
          return Err(
            DerivativeSingularity(
              "wrap_func",
              x0[i],
              "function non-finite at finite-difference stencil",
            ),
          )
        }
        partials[i] = (fp - fm) / (2.0 * h)
      }
      None => {
        // 4th-order Richardson extrapolation on central differences:
        // D(h) = (f(x+h) - f(x-h)) / (2h),  D_rich = (4*D(h/2) - D(h)) / 3
        let h = 1.0e-4 * scale
        let h2 = 0.5 * h
        let xp = x0.copy()
        let xm = x0.copy()
        xp[i] = x0[i] + h
        xm[i] = x0[i] - h
        let fp = f(xp)
        let fm = f(xm)
        xp[i] = x0[i] + h2
        xm[i] = x0[i] - h2
        let fp2 = f(xp)
        let fm2 = f(xm)
        if fp.is_finite() &&
          fm.is_finite() &&
          fp2.is_finite() &&
          fm2.is_finite() {
          let d1 = (fp - fm) / (2.0 * h)
          let d2 = (fp2 - fm2) / (2.0 * h2)
          partials[i] = (4.0 * d2 - d1) / 3.0
        } else if fp2.is_finite() && fm2.is_finite() {
          partials[i] = (fp2 - fm2) / (2.0 * h2)
        } else {
          return Err(
            DerivativeSingularity(
              "wrap_func",
              x0[i],
              "function non-finite at finite-difference stencil",
            ),
          )
        }
      }
    }
  }
  apply_nary(args, f0, partials)
}

///|
/// Lift a black-box function $f$ together with user-provided analytical partial
/// derivative functions `grad(x) -> Array[Double]`.
pub fn wrap_with_grad(
  f : (Array[Double]) -> Double,
  grad : (Array[Double]) -> Array[Double],
  args : Array[UFloat],
) -> Result[UFloat, UncertaintyError] {
  let x0 : Array[Double] = Array::makei(args.length(), fn(i) { args[i].nominal })
  let f0 = f(x0)
  let g0 = grad(x0)
  apply_nary(args, f0, g0)
}

///|
/// Convenience wrapper for a black-box unary function `f : (Double) -> Double`.
pub fn wrap_unary(
  f : (Double) -> Double,
  x : UFloat,
  step? : Double,
) -> Result[UFloat, UncertaintyError] {
  match step {
    Some(s) => wrap_func(fn(xs) { f(xs[0]) }, [x], step=s)
    None => wrap_func(fn(xs) { f(xs[0]) }, [x])
  }
}

///|
/// Convenience wrapper for a black-box binary function `f : (Double, Double) -> Double`.
pub fn wrap_binary(
  f : (Double, Double) -> Double,
  x : UFloat,
  y : UFloat,
  step? : Double,
) -> Result[UFloat, UncertaintyError] {
  match step {
    Some(s) => wrap_func(fn(xs) { f(xs[0], xs[1]) }, [x, y], step=s)
    None => wrap_func(fn(xs) { f(xs[0], xs[1]) }, [x, y])
  }
}
