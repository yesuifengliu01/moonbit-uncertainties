///|
/// Extract nominal values from an array of `UFloat`, matching `unumpy.nominal_values`.
pub fn nominal_values(values : Array[UFloat]) -> Array[Double] {
  Array::makei(values.length(), fn(i) { values[i].nominal_value() })
}

///|
/// Extract standard deviations from an array of `UFloat`, matching `unumpy.std_devs`.
pub fn std_devs(values : Array[UFloat]) -> Array[Double] {
  Array::makei(values.length(), fn(i) { values[i].std_dev() })
}

///|
/// Sum an array of `UFloat` preserving all correlations.
pub fn usum(values : Array[UFloat]) -> UFloat {
  let mut acc = constant(0.0)
  for v in values {
    acc = acc + v
  }
  acc
}

///|
/// Unweighted arithmetic mean $\frac{1}{n} \sum_i x_i$ preserving correlations.
pub fn arithmetic_mean(
  values : Array[UFloat],
) -> Result[UFloat, UncertaintyError] {
  let n = values.length()
  if n == 0 {
    return Err(DimensionMismatch("cannot compute mean of empty array"))
  }
  usum(values).div_scalar(n.to_double())
}

///|
/// Inverse-variance weighted mean $\bar{x} = \frac{\sum w_i x_i}{\sum w_i}$ where
/// $w_i = 1 / \sigma_i^2$.
///
/// Computed directly in `UFloat` affine arithmetic so any shared systematic errors or
/// correlations among `values` are faithfully propagated into the resulting uncertainty.
pub fn weighted_mean(
  values : Array[UFloat],
) -> Result[UFloat, UncertaintyError] {
  let n = values.length()
  if n == 0 {
    return Err(DimensionMismatch("cannot compute weighted_mean of empty array"))
  }
  let mut w_sum = 0.0
  let weights : Array[Double] = []
  for i in 0..<n {
    let s = values[i].std_dev()
    if s <= 0.0 {
      return Err(
        ZeroStdDev(
          "weighted_mean requires positive std_dev for all elements (index \{i} has 0)",
        ),
      )
    }
    let w = 1.0 / (s * s)
    weights.push(w)
    w_sum += w
  }
  let mut acc = constant(0.0)
  for i in 0..<n {
    acc = acc + values[i].mul_scalar(weights[i] / w_sum)
  }
  Ok(acc)
}

///|
/// Solve dense linear system $A x = b$ via Gaussian elimination with partial pivoting.
fn solve_dense_linear(
  a_in : Array[Array[Double]],
  b_in : Array[Double],
) -> Result[Array[Double], UncertaintyError] {
  let n = b_in.length()
  let a : Array[Array[Double]] = Array::makei(n, fn(i) {
    Array::makei(n, fn(j) { a_in[i][j] })
  })
  let b : Array[Double] = b_in.copy()
  for k in 0..<n {
    let mut piv = k
    let mut best = a[k][k].abs()
    for i in (k + 1)..<n {
      let cur = a[i][k].abs()
      if cur > best {
        best = cur
        piv = i
      }
    }
    if best < 1.0e-15 {
      return Err(
        SingularSystem("covariance matrix is singular or rank-deficient"),
      )
    }
    if piv != k {
      let tmp_row = a[k]
      a[k] = a[piv]
      a[piv] = tmp_row
      let tmp_b = b[k]
      b[k] = b[piv]
      b[piv] = tmp_b
    }
    let diag = a[k][k]
    for i in (k + 1)..<n {
      let factor = a[i][k] / diag
      a[i][k] = 0.0
      for j in (k + 1)..<n {
        a[i][j] = a[i][j] - factor * a[k][j]
      }
      b[i] = b[i] - factor * b[k]
    }
  }
  let x : Array[Double] = Array::make(n, 0.0)
  for rev in 0..<n {
    let i = n - 1 - rev
    let mut sum = b[i]
    for j in (i + 1)..<n {
      sum -= a[i][j] * x[j]
    }
    x[i] = sum / a[i][i]
  }
  Ok(x)
}

///|
/// Generalized Least Squares (BLUE) minimum-variance weighted mean for correlated inputs:
/// $\hat{\mu} = \frac{\mathbf{1}^T \Sigma^{-1} \mathbf{x}}{\mathbf{1}^T \Sigma^{-1} \mathbf{1}}$.
///
/// Propagates correlations in `UFloat` arithmetic so $\operatorname{Var}(\hat{\mu}) =
/// (\mathbf{1}^T \Sigma^{-1} \mathbf{1})^{-1}$.
pub fn gls_weighted_mean(
  values : Array[UFloat],
) -> Result[UFloat, UncertaintyError] {
  let n = values.length()
  if n == 0 {
    return Err(
      DimensionMismatch("cannot compute gls_weighted_mean of empty array"),
    )
  }
  let cov = covariance_matrix(values)
  let ones : Array[Double] = Array::make(n, 1.0)
  let w_raw = match solve_dense_linear(cov, ones) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut denom = 0.0
  for w in w_raw {
    denom += w
  }
  if denom.abs() < 1.0e-15 {
    return Err(SingularSystem("sum of inverse-covariance weights is zero"))
  }
  let mut acc = constant(0.0)
  for i in 0..<n {
    acc = acc + values[i].mul_scalar(w_raw[i] / denom)
  }
  Ok(acc)
}

///|
/// Weighted (or ordinary) linear least-squares regression $y = a + b x$.
///
/// Uses inverse-variance weights $w_i = 1 / \sigma_{y_i}^2$ when all $\sigma_{y_i} > 0$,
/// or equal weights ($w_i = 1$) if all $y_i$ are exact.
/// Because `slope` ($b$) and `intercept` ($a$) are constructed directly as affine
/// combinations of `ys : Array[UFloat]`, they automatically preserve:
/// 1. Exact analytical covariance $\operatorname{Cov}(a, b) = -\frac{\sum w_i x_i}{\Delta}$,
/// 2. Any shared upstream systematic uncertainties among `ys`, and
/// 3. Minimum-variance correlated prediction via `predict_linear(fit, x)`.
pub fn linear_fit(
  xs : Array[Double],
  ys : Array[UFloat],
) -> Result[LinearFitResult, UncertaintyError] {
  let n = xs.length()
  if n != ys.length() {
    return Err(
      DimensionMismatch(
        "xs length \{n} does not match ys length \{ys.length()}",
      ),
    )
  }
  if n < 2 {
    return Err(DimensionMismatch("linear_fit requires at least 2 data points"))
  }
  for i in 0..<n {
    if !xs[i].is_finite() {
      return Err(NonFiniteValue("xs[\{i}] must be finite"))
    }
  }
  let mut all_pos_std = true
  let mut all_zero_std = true
  for i in 0..<n {
    let s = ys[i].std_dev()
    if s > 0.0 {
      all_zero_std = false
    } else {
      all_pos_std = false
    }
  }
  if !all_pos_std && !all_zero_std {
    return Err(
      ZeroStdDev(
        "linear_fit requires either all positive std_devs (WLS) or all zero std_devs (OLS)",
      ),
    )
  }
  let weights : Array[Double] = Array::makei(n, fn(i) {
    if all_pos_std {
      let s = ys[i].std_dev()
      1.0 / (s * s)
    } else {
      1.0
    }
  })

  let mut s0 = 0.0
  let mut sx = 0.0
  let mut sxx = 0.0
  for i in 0..<n {
    let w = weights[i]
    s0 += w
    sx += w * xs[i]
    sxx += w * xs[i] * xs[i]
  }
  let delta = s0 * sxx - sx * sx
  if delta.abs() < 1.0e-15 * 1.0.max(s0 * sxx) {
    return Err(
      SingularSystem("degenerate design matrix: all x values are identical"),
    )
  }

  let mut intercept = constant(0.0)
  let mut slope = constant(0.0)
  for i in 0..<n {
    let w = weights[i]
    let c_a = w * (sxx - sx * xs[i]) / delta
    let c_b = w * (s0 * xs[i] - sx) / delta
    intercept = intercept + ys[i].mul_scalar(c_a)
    slope = slope + ys[i].mul_scalar(c_b)
  }

  let a_nom = intercept.nominal_value()
  let b_nom = slope.nominal_value()
  let mut chi2 = 0.0
  for i in 0..<n {
    let resid = ys[i].nominal_value() - (a_nom + b_nom * xs[i])
    chi2 += weights[i] * resid * resid
  }
  let dof = n - 2
  let reduced_chi2 = if dof > 0 { chi2 / dof.to_double() } else { 0.0 }
  let cov_ab = covariance(slope, intercept)
  let prod_s = slope.std_dev() * intercept.std_dev()
  let corr_ab = if prod_s > 0.0 { cov_ab / prod_s } else { 0.0 }

  Ok({
    slope,
    intercept,
    cov_slope_intercept: cov_ab,
    corr_slope_intercept: corr_ab,
    chi2,
    dof,
    reduced_chi2,
  })
}

///|
/// Evaluate a linear regression model $y(x) = a + b x$ at an uncertain or exact `x`,
/// automatically accounting for the slope–intercept covariance.
pub fn predict_linear(fit : LinearFitResult, x : UFloat) -> UFloat {
  fit.intercept + fit.slope * x
}

///|
/// Element-wise vector addition for `Array[UFloat]`.
pub fn uvec_add(
  a : Array[UFloat],
  b : Array[UFloat],
) -> Result[Array[UFloat], UncertaintyError] {
  if a.length() != b.length() {
    return Err(
      DimensionMismatch("uvec_add: length \{a.length()} != \{b.length()}"),
    )
  }
  Ok(Array::makei(a.length(), fn(i) { a[i] + b[i] }))
}

///|
/// Element-wise vector subtraction for `Array[UFloat]`.
pub fn uvec_sub(
  a : Array[UFloat],
  b : Array[UFloat],
) -> Result[Array[UFloat], UncertaintyError] {
  if a.length() != b.length() {
    return Err(
      DimensionMismatch("uvec_sub: length \{a.length()} != \{b.length()}"),
    )
  }
  Ok(Array::makei(a.length(), fn(i) { a[i] - b[i] }))
}

///|
/// Scale a `UFloat` vector by an uncertain scalar.
pub fn uvec_scale(s : UFloat, v : Array[UFloat]) -> Array[UFloat] {
  Array::makei(v.length(), fn(i) { s * v[i] })
}

///|
/// Dot product $\sum_i a_i b_i$ with full correlation propagation.
pub fn uvec_dot(
  a : Array[UFloat],
  b : Array[UFloat],
) -> Result[UFloat, UncertaintyError] {
  if a.length() != b.length() {
    return Err(
      DimensionMismatch("uvec_dot: length \{a.length()} != \{b.length()}"),
    )
  }
  let mut acc = constant(0.0)
  for i in 0..<a.length() {
    acc = acc + a[i] * b[i]
  }
  Ok(acc)
}

///|
/// Euclidean norm $\|\mathbf{v}\|_2 = \sqrt{\sum_i v_i^2}$ with analytical partials.
pub fn uvec_norm(v : Array[UFloat]) -> Result[UFloat, UncertaintyError] {
  hypot_n(v)
}

///|
/// Matrix-vector product $y = A x$ with full correlation propagation across all entries.
pub fn umat_vec_mul(
  mat : Array[Array[UFloat]],
  vec : Array[UFloat],
) -> Result[Array[UFloat], UncertaintyError] {
  let rows = mat.length()
  let cols = vec.length()
  let out : Array[UFloat] = []
  for r in 0..<rows {
    if mat[r].length() != cols {
      return Err(
        DimensionMismatch(
          "umat_vec_mul: row \{r} has length \{mat[r].length()}, expected \{cols}",
        ),
      )
    }
    let mut acc = constant(0.0)
    for c in 0..<cols {
      acc = acc + mat[r][c] * vec[c]
    }
    out.push(acc)
  }
  Ok(out)
}

///|
/// Matrix-matrix product $C = A B$ with full correlation propagation.
pub fn umat_mul(
  a : Array[Array[UFloat]],
  b : Array[Array[UFloat]],
) -> Result[Array[Array[UFloat]], UncertaintyError] {
  let m = a.length()
  if m == 0 {
    return Ok([])
  }
  let k = a[0].length()
  for r in 0..<m {
    if a[r].length() != k {
      return Err(DimensionMismatch("umat_mul: ragged matrix A at row \{r}"))
    }
  }
  if b.length() != k {
    return Err(
      DimensionMismatch(
        "umat_mul: A has \{k} cols but B has \{b.length()} rows",
      ),
    )
  }
  let n = if k == 0 { 0 } else { b[0].length() }
  for r in 0..<k {
    if b[r].length() != n {
      return Err(DimensionMismatch("umat_mul: ragged matrix B at row \{r}"))
    }
  }
  let out : Array[Array[UFloat]] = Array::makei(m, fn(i) {
    Array::makei(n, fn(j) {
      let mut acc = constant(0.0)
      for p in 0..<k {
        acc = acc + a[i][p] * b[p][j]
      }
      acc
    })
  })
  Ok(out)
}

///|
/// Exact propagated determinant of a $2 \times 2$ matrix of `UFloat`s.
pub fn udet2(mat : Array[Array[UFloat]]) -> Result[UFloat, UncertaintyError] {
  if mat.length() != 2 || mat[0].length() != 2 || mat[1].length() != 2 {
    return Err(DimensionMismatch("udet2 requires a 2x2 matrix"))
  }
  Ok(mat[0][0] * mat[1][1] - mat[0][1] * mat[1][0])
}

///|
/// Exact propagated determinant of a $3 \times 3$ matrix of `UFloat`s.
pub fn udet3(mat : Array[Array[UFloat]]) -> Result[UFloat, UncertaintyError] {
  if mat.length() != 3 ||
    mat[0].length() != 3 ||
    mat[1].length() != 3 ||
    mat[2].length() != 3 {
    return Err(DimensionMismatch("udet3 requires a 3x3 matrix"))
  }
  let t0 = mat[0][0] * (mat[1][1] * mat[2][2] - mat[1][2] * mat[2][1])
  let t1 = mat[0][1] * (mat[1][0] * mat[2][2] - mat[1][2] * mat[2][0])
  let t2 = mat[0][2] * (mat[1][0] * mat[2][1] - mat[1][1] * mat[2][0])
  Ok(t0 - t1 + t2)
}
