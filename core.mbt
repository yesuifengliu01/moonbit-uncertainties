///|
let next_var_id_counter : Ref[Int32] = Ref(1)

///|
fn alloc_var_id() -> VarId {
  let id = next_var_id_counter.val
  next_var_id_counter.val = id + 1
  { id, }
}

///|
fn clone_terms(src : Map[VarId, DerivTerm]) -> Map[VarId, DerivTerm] {
  let out : Map[VarId, DerivTerm] = Map([])
  for k, v in src {
    out[k] = v
  }
  out
}

///|
fn sorted_terms(u : UFloat) -> Array[DerivTerm] {
  let arr : Array[DerivTerm] = []
  for _, term in u.terms {
    arr.push(term)
  }
  arr.sort_by(fn(a, b) { a.source.id.id.compare(b.source.id.id) })
  arr
}

///|
/// Construct a fresh independent uncertain scalar variable with a unique `VarId`.
///
/// Rejects negative `std_dev` with `Err(NegativeStdDev)` and non-finite inputs
/// with `Err(NonFiniteValue)`.
pub fn ufloat(
  nominal : Double,
  std_dev : Double,
  tag? : String,
) -> Result[UFloat, UncertaintyError] {
  if !nominal.is_finite() {
    return Err(NonFiniteValue("nominal value must be finite"))
  }
  if !std_dev.is_finite() {
    return Err(NonFiniteValue("std_dev must be finite"))
  }
  if std_dev < 0.0 {
    return Err(NegativeStdDev(std_dev))
  }
  let vid = alloc_var_id()
  let src : SourceVar = { id: vid, nominal, std_dev, tag, }
  let terms : Map[VarId, DerivTerm] = Map([])
  terms[vid] = { source: src, deriv: 1.0, }
  Ok({ nominal, terms, })
}

///|
/// Construct an exact (zero-uncertainty) `UFloat` constant with no variable dependencies.
pub fn constant(value : Double) -> UFloat {
  { nominal: value, terms: Map([]), }
}

///|
/// Construct an independent `UFloat` with an explicit caller-supplied `VarId`.
/// Intended for deterministic serialization/reconstruction; callers are responsible
/// for ensuring IDs do not collide across independent variables.
pub fn ufloat_with_id(
  id : Int32,
  nominal : Double,
  std_dev : Double,
  tag? : String,
) -> Result[UFloat, UncertaintyError] {
  if !nominal.is_finite() {
    return Err(NonFiniteValue("nominal value must be finite"))
  }
  if !std_dev.is_finite() {
    return Err(NonFiniteValue("std_dev must be finite"))
  }
  if std_dev < 0.0 {
    return Err(NegativeStdDev(std_dev))
  }
  if id >= next_var_id_counter.val {
    next_var_id_counter.val = id + 1
  }
  let vid : VarId = { id, }
  let src : SourceVar = { id: vid, nominal, std_dev, tag, }
  let terms : Map[VarId, DerivTerm] = Map([])
  terms[vid] = { source: src, deriv: 1.0, }
  Ok({ nominal, terms, })
}

///|
/// Return the nominal (central / mean) value of this `UFloat`.
pub fn UFloat::nominal_value(self : UFloat) -> Double {
  self.nominal
}

///|
/// Return the propagated linear variance $\text{Var}(y) = \sum_i \left(\frac{\partial y}{\partial x_i} \sigma_i\right)^2$.
pub fn UFloat::variance(self : UFloat) -> Double {
  let terms = sorted_terms(self)
  let mut sum = 0.0
  for t in terms {
    let contrib = t.deriv * t.source.std_dev
    sum += contrib * contrib
  }
  sum
}

///|
/// Return the propagated 1-sigma standard deviation $\sigma_y = \sqrt{\text{Var}(y)}$.
pub fn UFloat::std_dev(self : UFloat) -> Double {
  self.variance().sqrt()
}

///|
/// Convenience top-level accessor matching `uncertainties.nominal_value(x)`.
pub fn nominal_value(x : UFloat) -> Double {
  x.nominal_value()
}

///|
/// Convenience top-level accessor matching `uncertainties.std_dev(x)`.
pub fn std_dev(x : UFloat) -> Double {
  x.std_dev()
}

///|
/// Return the optional tag if this `UFloat` represents a single primitive variable.
pub fn UFloat::tag(self : UFloat) -> String? {
  if self.terms.length() == 1 {
    for _, t in self.terms {
      if t.deriv == 1.0 && t.source.nominal == self.nominal {
        return t.source.tag
      }
    }
  }
  None
}

///|
/// Return the map of partial derivatives $\partial y / \partial x_i$ keyed by `VarId`.
pub fn UFloat::derivatives(self : UFloat) -> Map[VarId, Double] {
  let out : Map[VarId, Double] = Map([])
  for k, t in self.terms {
    out[k] = t.deriv
  }
  out
}

///|
/// Return the partial derivative of `self` with respect to a specific primitive `VarId`
/// (returns `0.0` if `self` does not depend on `var_id`).
pub fn UFloat::derivative_wrt(self : UFloat, var_id : VarId) -> Double {
  match self.terms.get(var_id) {
    Some(t) => t.deriv
    None => 0.0
  }
}

///|
/// Return the partial derivative of `self` with respect to a primitive variable `v`.
/// Fails if `v` is not a single primitive variable.
pub fn UFloat::derivative_wrt_var(
  self : UFloat,
  v : UFloat,
) -> Result[Double, UncertaintyError] {
  if v.terms.length() != 1 {
    return Err(
      DomainError(
        "derivative_wrt_var", "target must be a single independent primitive variable",
      ),
    )
  }
  for vid, t in v.terms {
    if t.deriv != 1.0 {
      return Err(
        DomainError(
          "derivative_wrt_var", "target must be a primitive variable with unit derivative",
        ),
      )
    }
    return Ok(self.derivative_wrt(vid))
  }
  Err(DomainError("derivative_wrt_var", "empty variable"))
}

///|
/// Return the unique `VarId` if `self` is a single primitive variable.
pub fn UFloat::var_id(self : UFloat) -> VarId? {
  if self.terms.length() == 1 {
    for vid, t in self.terms {
      if t.deriv == 1.0 && t.source.nominal == self.nominal {
        return Some(vid)
      }
    }
  }
  None
}

///|
/// Return all independent source variables that contribute to this `UFloat`, sorted by `VarId`.
pub fn UFloat::source_vars(self : UFloat) -> Array[SourceVar] {
  let terms = sorted_terms(self)
  let out : Array[SourceVar] = []
  for t in terms {
    out.push(t.source)
  }
  out
}

///|
/// Return per-variable error components $\Delta_i = |\partial y / \partial x_i| \sigma_i$,
/// matching `uncertainties.UFloat.error_components()`, sorted deterministically by `VarId`.
pub fn UFloat::error_components(self : UFloat) -> Array[ErrorComponentEntry] {
  let terms = sorted_terms(self)
  let total_var = self.variance()
  let out : Array[ErrorComponentEntry] = []
  for t in terms {
    let contrib = (t.deriv * t.source.std_dev).abs()
    let var_c = contrib * contrib
    let share = if total_var > 0.0 { var_c / total_var } else { 0.0 }
    out.push({
      var_id: t.source.id,
      tag: t.source.tag,
      derivative: t.deriv,
      source_std_dev: t.source.std_dev,
      contribution: contrib,
      variance_contribution: var_c,
      variance_share: share,
    })
  }
  out
}

///|
/// Aggregate variance contributions by source variable `tag` (untagged variables are
/// labelled `"Var(<id>)"`), sorted in descending order of variance share.
pub fn UFloat::tag_error_components(self : UFloat) -> Array[TagBudgetEntry] {
  let comps = self.error_components()
  let total_var = self.variance()
  let grouped_var : Map[String, Double] = Map([])
  let grouped_cnt : Map[String, Int32] = Map([])
  for c in comps {
    let label = match c.tag {
      Some(t) => if t.is_empty() { "Var(\{c.var_id.id})" } else { t }
      None => "Var(\{c.var_id.id})"
    }
    let prev_v = match grouped_var.get(label) {
      Some(v) => v
      None => 0.0
    }
    let prev_n = match grouped_cnt.get(label) {
      Some(n) => n
      None => 0
    }
    grouped_var[label] = prev_v + c.variance_contribution
    grouped_cnt[label] = prev_n + 1
  }
  let rows : Array[(String, Double, Int32)] = []
  for label, v in grouped_var {
    let cnt = match grouped_cnt.get(label) {
      Some(n) => n
      None => 0
    }
    rows.push((label, v, cnt))
  }
  // Sort descending by variance contribution, tie-breaking lexicographically by label
  rows.sort_by(fn(a, b) {
    if a.1 > b.1 {
      -1
    } else if a.1 < b.1 {
      1
    } else {
      a.0.compare(b.0)
    }
  })
  let out : Array[TagBudgetEntry] = []
  let mut cum = 0.0
  for row in rows {
    let (label, var_c, cnt) = row
    let share = if total_var > 0.0 { var_c / total_var } else { 0.0 }
    cum += share
    out.push({
      label,
      contribution: var_c.sqrt(),
      variance_contribution: var_c,
      variance_share: share,
      cumulative_share: if cum > 1.0 {
        1.0
      } else {
        cum
      },
      var_count: cnt,
    })
  }
  out
}

///|
/// Signed z-score `(value - self.nominal_value()) / self.std_dev()`,
/// matching `uncertainties.UFloat.std_score(value)`.
pub fn UFloat::std_score(
  self : UFloat,
  value : Double,
) -> Result[Double, UncertaintyError] {
  if !value.is_finite() {
    return Err(NonFiniteValue("reference value must be finite"))
  }
  let s = self.std_dev()
  if s == 0.0 {
    return Err(
      ZeroStdDev("cannot compute std_score when standard deviation is zero"),
    )
  }
  Ok((value - self.nominal) / s)
}

///|
/// Statistical compatibility z-score between two potentially correlated `UFloat`
/// quantities: `(a - b).nominal_value() / (a - b).std_dev()`.
///
/// Automatically accounts for correlation between `a` and `b` via `(a - b)`!
pub fn z_score(a : UFloat, b : UFloat) -> Result[Double, UncertaintyError] {
  let diff = a - b
  let s = diff.std_dev()
  if s == 0.0 {
    return Err(ZeroStdDev("difference (a - b) has zero standard deviation"))
  }
  Ok(diff.nominal / s)
}

///|
/// Compute the exact linear covariance between two `UFloat` quantities:
/// $\text{Cov}(a, b) = \sum_v \frac{\partial a}{\partial v} \frac{\partial b}{\partial v} \sigma_v^2$.
pub fn covariance(a : UFloat, b : UFloat) -> Double {
  let a_terms = sorted_terms(a)
  let mut sum = 0.0
  for ta in a_terms {
    match b.terms.get(ta.source.id) {
      Some(tb) => {
        let s = ta.source.std_dev
        sum += ta.deriv * tb.deriv * s * s
      }
      None => ()
    }
  }
  sum
}

///|
/// Compute the symmetric $n \times n$ covariance matrix of a sequence of `UFloat` values,
/// matching `uncertainties.covariance_matrix`.
pub fn covariance_matrix(values : Array[UFloat]) -> Array[Array[Double]] {
  let n = values.length()
  let mat : Array[Array[Double]] = Array::makei(n, fn(_) { Array::make(n, 0.0) })
  for i in 0..<n {
    mat[i][i] = values[i].variance()
    for j in (i + 1)..<n {
      let c = covariance(values[i], values[j])
      mat[i][j] = c
      mat[j][i] = c
    }
  }
  mat
}

///|
/// Compute the symmetric $n \times n$ Pearson correlation matrix of a sequence of `UFloat`
/// values, matching `uncertainties.correlation_matrix`.
///
/// Returns `Err(ZeroStdDev)` if any element has zero standard deviation.
pub fn correlation_matrix(
  values : Array[UFloat],
) -> Result[Array[Array[Double]], UncertaintyError] {
  let n = values.length()
  let stds : Array[Double] = []
  for i in 0..<n {
    let s = values[i].std_dev()
    if s == 0.0 {
      return Err(
        ZeroStdDev(
          "element at index \{i} has zero standard deviation; correlation undefined",
        ),
      )
    }
    stds.push(s)
  }
  let cov = covariance_matrix(values)
  let corr : Array[Array[Double]] = Array::makei(n, fn(_) {
    Array::make(n, 0.0)
  })
  for i in 0..<n {
    corr[i][i] = 1.0
    for j in (i + 1)..<n {
      let mut r = cov[i][j] / (stds[i] * stds[j])
      if r > 1.0 && r < 1.0 + 1.0e-12 {
        r = 1.0
      } else if r < -1.0 && r > -1.0 - 1.0e-12 {
        r = -1.0
      }
      corr[i][j] = r
      corr[j][i] = r
    }
  }
  Ok(corr)
}

///|
/// Cyclic Jacobi symmetric eigendecomposition for an $n \times n$ symmetric matrix `A`.
/// Returns `(eigenvalues, eigenvectors)` where `eigenvectors[row][col]` is the `col`-th
/// orthonormal eigenvector, sorted in descending order of eigenvalue:
/// $A = V \operatorname{diag}(\lambda) V^T$.
fn jacobi_symmetric_eigen(
  sym_mat : Array[Array[Double]],
) -> (Array[Double], Array[Array[Double]]) {
  let n = sym_mat.length()
  if n == 0 {
    return ([], [])
  }
  let a : Array[Array[Double]] = Array::makei(n, fn(i) {
    Array::makei(n, fn(j) { sym_mat[i][j] })
  })
  let v : Array[Array[Double]] = Array::makei(n, fn(i) {
    Array::makei(n, fn(j) { if i == j { 1.0 } else { 0.0 } })
  })
  if n == 1 {
    return ([a[0][0]], v)
  }

  // Scale tolerance relative to Frobenius norm
  let mut frob2 = 0.0
  for i in 0..<n {
    for j in 0..<n {
      frob2 += a[i][j] * a[i][j]
    }
  }
  let scale = frob2.sqrt()
  if scale == 0.0 {
    return (Array::make(n, 0.0), v)
  }
  let tol = 1.0e-15 * scale
  let max_sweeps = 100

  for _ in 0..<max_sweeps {
    let mut max_off = 0.0
    for p in 0..<n {
      for q in (p + 1)..<n {
        let apq = a[p][q].abs()
        if apq > max_off {
          max_off = apq
        }
      }
    }
    if max_off <= tol {
      break
    }
    for p in 0..<n {
      for q in (p + 1)..<n {
        let apq = a[p][q]
        if apq.abs() <= tol * 0.1 {
          continue
        }
        let app = a[p][p]
        let aqq = a[q][q]
        let tau = (aqq - app) / (2.0 * apq)
        let t = if tau >= 0.0 {
          1.0 / (tau + (1.0 + tau * tau).sqrt())
        } else {
          -1.0 / (-tau + (1.0 + tau * tau).sqrt())
        }
        let c = 1.0 / (1.0 + t * t).sqrt()
        let s = t * c
        let h = t * apq

        a[p][p] = app - h
        a[q][q] = aqq + h
        a[p][q] = 0.0
        a[q][p] = 0.0

        for r in 0..<n {
          if r != p && r != q {
            let arp = a[r][p]
            let arq = a[r][q]
            let new_rp = c * arp - s * arq
            let new_rq = s * arp + c * arq
            a[r][p] = new_rp
            a[p][r] = new_rp
            a[r][q] = new_rq
            a[q][r] = new_rq
          }
        }
        for r in 0..<n {
          let vrp = v[r][p]
          let vrq = v[r][q]
          v[r][p] = c * vrp - s * vrq
          v[r][q] = s * vrp + c * vrq
        }
      }
    }
  }

  // Extract eigenvalues and sort descending with deterministic eigenvector sign normalization
  let order : Array[Int32] = Array::makei(n, fn(i) { i })
  order.sort_by(fn(i, j) {
    if a[i][i] > a[j][j] {
      -1
    } else if a[i][i] < a[j][j] {
      1
    } else {
      i.compare(j)
    }
  })

  let evals : Array[Double] = Array::makei(n, fn(k) { a[order[k]][order[k]] })
  let evecs : Array[Array[Double]] = Array::makei(n, fn(_) {
    Array::make(n, 0.0)
  })
  for k in 0..<n {
    let col = order[k]
    // Canonical sign: make the entry of largest magnitude positive
    let mut best_row = 0
    let mut best_abs = -1.0
    for r in 0..<n {
      let cur = v[r][col].abs()
      if cur > best_abs {
        best_abs = cur
        best_row = r
      }
    }
    let sign = if v[best_row][col] < 0.0 { -1.0 } else { 1.0 }
    for r in 0..<n {
      evecs[r][k] = sign * v[r][col]
    }
  }
  (evals, evecs)
}

///|
/// Construct correlated `UFloat` variables from nominal values and a symmetric
/// positive semi-definite covariance matrix, matching `uncertainties.correlated_values`.
///
/// Uses symmetric Cyclic Jacobi eigendecomposition $\Sigma = Q \Lambda Q^T$ to construct
/// orthogonal independent latent source variables, supporting both full-rank and
/// rank-deficient (e.g., $\rho = \pm 1$ or zero-variance) covariance matrices.
pub fn correlated_values(
  nom_values : Array[Double],
  cov_matrix : Array[Array[Double]],
  tags? : Array[String?],
) -> Result[Array[UFloat], UncertaintyError] {
  let n = nom_values.length()
  if cov_matrix.length() != n {
    return Err(
      DimensionMismatch(
        "cov_matrix has \{cov_matrix.length()} rows, expected \{n}",
      ),
    )
  }
  match tags {
    Some(ts) =>
      if ts.length() != n {
        return Err(
          DimensionMismatch("tags has length \{ts.length()}, expected \{n}"),
        )
      }
    None => ()
  }
  for i in 0..<n {
    if !nom_values[i].is_finite() {
      return Err(NonFiniteValue("nom_values[\{i}] must be finite"))
    }
    if cov_matrix[i].length() != n {
      return Err(
        DimensionMismatch(
          "cov_matrix[\{i}] has length \{cov_matrix[i].length()}, expected \{n}",
        ),
      )
    }
    for j in 0..<n {
      if !cov_matrix[i][j].is_finite() {
        return Err(NonFiniteValue("cov_matrix[\{i}][\{j}] must be finite"))
      }
    }
  }
  if n == 0 {
    return Ok([])
  }

  // Validate symmetry and symmetrize tiny rounding asymmetry
  let sym : Array[Array[Double]] = Array::makei(n, fn(_) { Array::make(n, 0.0) })
  for i in 0..<n {
    sym[i][i] = cov_matrix[i][i]
    for j in (i + 1)..<n {
      let a = cov_matrix[i][j]
      let b = cov_matrix[j][i]
      let diff = (a - b).abs()
      let scale = 1.0.max(a.abs()).max(b.abs())
      if diff > 1.0e-9 * scale {
        return Err(AsymmetricMatrix(i, j, diff))
      }
      let avg = 0.5 * (a + b)
      sym[i][j] = avg
      sym[j][i] = avg
    }
  }

  // Validate diagonal variances >= 0 and isolate active (positive-variance) indices
  let mut max_diag = 0.0
  for i in 0..<n {
    if sym[i][i] > max_diag {
      max_diag = sym[i][i]
    }
  }
  let diag_neg_tol = -1.0e-12 * 1.0.max(max_diag)
  let scales : Array[Double] = Array::make(n, 0.0)
  let active : Array[Int32] = []
  for i in 0..<n {
    if sym[i][i] < diag_neg_tol {
      return Err(NotPositiveSemiDefinite(sym[i][i]))
    }
    if sym[i][i] > 0.0 {
      scales[i] = sym[i][i].sqrt()
      active.push(i)
    } else {
      for j in 0..<n {
        if sym[i][j].abs() > 1.0e-12 * 1.0.max(max_diag) {
          return Err(NotPositiveSemiDefinite(-sym[i][j].abs()))
        }
      }
    }
  }

  // Scale-invariant eigendecomposition on normalized correlation submatrix R = D^-1 Sigma D^-1
  let m = active.length()
  let r_mat : Array[Array[Double]] = Array::makei(m, fn(ai) {
    let i = active[ai]
    Array::makei(m, fn(aj) {
      let j = active[aj]
      if ai == aj {
        1.0
      } else {
        sym[i][j] / (scales[i] * scales[j])
      }
    })
  })
  let (evals, evecs) = jacobi_symmetric_eigen(r_mat)
  let psd_tol = -1.0e-10 * 1.0.max(m.to_double())
  for k in 0..<m {
    if evals[k] < psd_tol {
      return Err(NotPositiveSemiDefinite(evals[k]))
    }
  }

  // Create orthogonal independent unit-scale latent source variables for non-zero eigenmodes
  let latent : Array[SourceVar] = []
  for k in 0..<m {
    let lam = if evals[k] > 1.0e-13 { evals[k] } else { 0.0 }
    let s = lam.sqrt()
    let vid = alloc_var_id()
    let mode_tag : String? = match tags {
      Some(ts) =>
        match ts[active[k]] {
          Some(t) => Some(t)
          None => Some("eigenmode_\{k}")
        }
      None => None
    }
    latent.push({ id: vid, nominal: 0.0, std_dev: s, tag: mode_tag, })
  }

  // Build X_i = nom_i + scales[i] * sum_k Q[ai][k] * u_k
  let out : Array[UFloat] = Array::makei(n, fn(i) {
    { nominal: nom_values[i], terms: Map([]), }
  })
  for ai in 0..<m {
    let i = active[ai]
    let terms : Map[VarId, DerivTerm] = Map([])
    for k in 0..<m {
      let coeff = scales[i] * evecs[ai][k]
      if coeff != 0.0 && latent[k].std_dev > 0.0 {
        terms[latent[k].id] = { source: latent[k], deriv: coeff, }
      }
    }
    out[i] = { nominal: nom_values[i], terms, }
  }
  Ok(out)
}

///|
/// Construct correlated `UFloat` variables from `(nominal, std_dev)` pairs and a
/// symmetric Pearson correlation matrix, matching `uncertainties.correlated_values_norm`.
pub fn correlated_values_norm(
  nom_stds : Array[(Double, Double)],
  corr_matrix : Array[Array[Double]],
  tags? : Array[String?],
) -> Result[Array[UFloat], UncertaintyError] {
  let n = nom_stds.length()
  if corr_matrix.length() != n {
    return Err(
      DimensionMismatch(
        "corr_matrix has \{corr_matrix.length()} rows, expected \{n}",
      ),
    )
  }
  let noms : Array[Double] = []
  let stds : Array[Double] = []
  for i in 0..<n {
    let (nom, s) = nom_stds[i]
    if !nom.is_finite() || !s.is_finite() {
      return Err(NonFiniteValue("nom_stds[\{i}] must have finite values"))
    }
    if s < 0.0 {
      return Err(NegativeStdDev(s))
    }
    noms.push(nom)
    stds.push(s)
  }
  for i in 0..<n {
    if corr_matrix[i].length() != n {
      return Err(
        DimensionMismatch(
          "corr_matrix[\{i}] has length \{corr_matrix[i].length()}, expected \{n}",
        ),
      )
    }
    for j in 0..<n {
      let r = corr_matrix[i][j]
      if !r.is_finite() {
        return Err(NonFiniteValue("corr_matrix[\{i}][\{j}] must be finite"))
      }
      if i == j {
        if (r - 1.0).abs() > 1.0e-9 {
          return Err(
            InvalidCorrelationMatrix(
              "diagonal entry corr[\{i}][\{i}] must be 1.0, got \{r}",
            ),
          )
        }
      } else if r.abs() > 1.0 + 1.0e-9 {
        return Err(
          InvalidCorrelationMatrix(
            "off-diagonal entry corr[\{i}][\{j}] = \{r} outside [-1, 1]",
          ),
        )
      }
    }
  }
  let cov : Array[Array[Double]] = Array::makei(n, fn(i) {
    Array::makei(n, fn(j) { stds[i] * stds[j] * corr_matrix[i][j] })
  })
  match tags {
    Some(ts) => correlated_values(noms, cov, tags=ts)
    None => correlated_values(noms, cov)
  }
}

///|
pub impl ToJson for UFloat with fn to_json(self) {
  let comps = self.error_components()
  let deriv_obj : Map[String, Json] = Map([])
  for c in comps {
    deriv_obj[c.var_id.id.to_string()] = ToJson::to_json(c.derivative)
  }
  {
    "nominal_value": ToJson::to_json(self.nominal),
    "std_dev": ToJson::to_json(self.std_dev()),
    "variance": ToJson::to_json(self.variance()),
    "derivatives": Json::object(deriv_obj),
  }
}

///|
pub impl Show for UFloat with fn output(self, logger) {
  logger.write_string(format_pm(self))
}
