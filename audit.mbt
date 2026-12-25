///|
/// Build a ranked Pareto `ErrorBudget` for `target`, grouped by variable `tag`.
pub fn build_error_budget(title : String, target : UFloat) -> ErrorBudget {
  let nom = target.nominal_value()
  let sd = target.std_dev()
  let var_total = target.variance()
  let rel : Double? = if nom != 0.0 { Some(sd / nom.abs()) } else { None }
  let entries = target.tag_error_components()
  let mut sum_shares = 0.0
  for e in entries {
    sum_shares += e.variance_share
  }
  {
    title,
    nominal: nom,
    std_dev: sd,
    variance: var_total,
    relative_std_dev: rel,
    entries,
    sum_variance_shares: sum_shares,
  }
}

///|
/// Independently audit an array of `UFloat` outputs against core mathematical invariants:
/// 1. Variance additivity identity: $\sum_v (\Delta_v)^2 = \operatorname{Var}(y)$
/// 2. Covariance matrix symmetry: $|\Sigma_{ij} - \Sigma_{ji}| = 0$
/// 3. Covariance positive semi-definiteness via independent Jacobi eigendecomposition
/// 4. Cauchy-Schwarz correlation bound: $|\rho_{ij}| \le 1$
/// 5. Exact correlation cancellation invariants: `(y - y).std_dev == 0` and `(y / y).std_dev == 0`
pub fn audit_uncertainties(
  outputs : Array[UFloat],
) -> UncertaintyAuditCertificate {
  let n = outputs.length()
  let violations : Array[String] = []
  let seen_sources : Map[VarId, Bool] = Map([])

  // 1. Variance additivity & cancellation invariants
  let mut max_var_err = 0.0
  let mut max_sub_cancel = 0.0
  let mut max_div_cancel = 0.0
  for idx in 0..<n {
    let y = outputs[idx]
    let comps = y.error_components()
    let mut sum_sq = 0.0
    for c in comps {
      seen_sources[c.var_id] = true
      sum_sq += c.contribution * c.contribution
    }
    let v = y.variance()
    let scale = 1.0.max(v)
    let err = (sum_sq - v).abs() / scale
    if err > max_var_err {
      max_var_err = err
    }
    if err > 1.0e-12 {
      violations.push(
        "variance additivity mismatch at output \{idx}: rel_err=\{err}",
      )
    }

    let sub_std = (y - y).std_dev()
    if sub_std > max_sub_cancel {
      max_sub_cancel = sub_std
    }
    if sub_std > 1.0e-14 {
      violations.push(
        "subtraction cancellation violated at output \{idx}: std(y-y)=\{sub_std}",
      )
    }

    if y.nominal_value().abs() > 1.0e-15 {
      let div_std = (y / y).std_dev()
      if div_std > max_div_cancel {
        max_div_cancel = div_std
      }
      if div_std > 1.0e-14 {
        violations.push(
          "division cancellation violated at output \{idx}: std(y/y)=\{div_std}",
        )
      }
    }
  }

  // 2. Covariance symmetry & PSD check
  let cov = covariance_matrix(outputs)
  let mut max_asym = 0.0
  for i in 0..<n {
    for j in (i + 1)..<n {
      let diff = (cov[i][j] - cov[j][i]).abs()
      if diff > max_asym {
        max_asym = diff
      }
    }
  }
  if max_asym > 1.0e-13 {
    violations.push("covariance asymmetry exceeded tolerance: \{max_asym}")
  }

  let mut min_eig = 0.0
  if n > 0 {
    let (evals, _) = jacobi_symmetric_eigen(cov)
    min_eig = evals[n - 1]
    let max_eig = if evals[0] > 0.0 { evals[0] } else { 0.0 }
    if min_eig < -1.0e-10 * 1.0.max(max_eig) {
      violations.push("covariance matrix is not PSD: min_eig=\{min_eig}")
    }
  }

  // 3. Cauchy-Schwarz correlation bound |rho_ij| <= 1
  let mut max_abs_corr = 0.0
  for i in 0..<n {
    let si = outputs[i].std_dev()
    if si <= 0.0 {
      continue
    }
    for j in 0..<n {
      let sj = outputs[j].std_dev()
      if sj <= 0.0 {
        continue
      }
      let rho = (cov[i][j] / (si * sj)).abs()
      if rho > max_abs_corr {
        max_abs_corr = rho
      }
      if rho > 1.0 + 1.0e-11 {
        violations.push("Cauchy-Schwarz violation at (\{i},\{j}): |rho|=\{rho}")
      }
    }
  }

  {
    certified: violations.is_empty(),
    output_count: n,
    source_count: seen_sources.length(),
    max_variance_additivity_error: max_var_err,
    max_covariance_asymmetry: max_asym,
    min_covariance_eigenvalue: min_eig,
    max_abs_correlation: max_abs_corr,
    cancellation_sub_max_std: max_sub_cancel,
    cancellation_div_max_std: max_div_cancel,
    finite_diff_checked: false,
    max_finite_diff_grad_error: 0.0,
    max_finite_diff_std_error: 0.0,
    violations,
  }
}

///|
/// Audit a derived `output : UFloat` against an independent scalar evaluator `oracle_fn`
/// of its input `inputs : Array[UFloat]`, cross-checking both finite-difference partial
/// derivatives and $J \Sigma J^T$ propagated standard deviation in addition to all
/// structural covariance and cancellation invariants.
pub fn audit_with_oracle(
  inputs : Array[UFloat],
  output : UFloat,
  oracle_fn : (Array[Double]) -> Double,
  grad_tol~ : Double = 1.0e-6,
  std_tol~ : Double = 1.0e-6,
) -> UncertaintyAuditCertificate {
  let base = audit_uncertainties([output])
  let violations = base.violations.copy()
  let mut max_grad_err = 0.0
  let mut max_std_err = 0.0

  match wrap_func(oracle_fn, inputs) {
    Err(e) =>
      violations.push("finite-difference oracle evaluation failed: \{e}")
    Ok(fd_out) => {
      let nom_diff = (output.nominal_value() - fd_out.nominal_value()).abs()
      let nom_scale = 1.0.max(output.nominal_value().abs())
      if nom_diff > 1.0e-10 * nom_scale {
        violations.push("nominal mismatch against oracle: diff=\{nom_diff}")
      }
      let std_scale = 1.0.max(fd_out.std_dev())
      max_std_err = (output.std_dev() - fd_out.std_dev()).abs() / std_scale
      if max_std_err > std_tol {
        violations.push(
          "propagated std_dev disagrees with finite-diff J*Sigma*J^T: rel_err=\{max_std_err}",
        )
      }
      // Compare derivatives with respect to every underlying source variable
      let all_ids : Map[VarId, Bool] = Map([])
      for vid, _ in output.terms {
        all_ids[vid] = true
      }
      for vid, _ in fd_out.terms {
        all_ids[vid] = true
      }
      for vid, _ in all_ids {
        let d_ana = output.derivative_wrt(vid)
        let d_fd = fd_out.derivative_wrt(vid)
        let scale = 1.0.max(d_ana.abs()).max(d_fd.abs())
        let rel = (d_ana - d_fd).abs() / scale
        if rel > max_grad_err {
          max_grad_err = rel
        }
      }
      if max_grad_err > grad_tol {
        violations.push(
          "gradient disagrees with finite-diff oracle: max_rel_err=\{max_grad_err}",
        )
      }
    }
  }

  {
    certified: violations.is_empty(),
    output_count: base.output_count,
    source_count: base.source_count,
    max_variance_additivity_error: base.max_variance_additivity_error,
    max_covariance_asymmetry: base.max_covariance_asymmetry,
    min_covariance_eigenvalue: base.min_covariance_eigenvalue,
    max_abs_correlation: base.max_abs_correlation,
    cancellation_sub_max_std: base.cancellation_sub_max_std,
    cancellation_div_max_std: base.cancellation_div_max_std,
    finite_diff_checked: true,
    max_finite_diff_grad_error: max_grad_err,
    max_finite_diff_std_error: max_std_err,
    violations,
  }
}

///|
/// Regression diff comparing named baseline and candidate `UFloat` outputs against
/// explicit nominal and standard-deviation tolerances (for CI regression gates).
pub fn compare_ufloats(
  baseline : Array[(String, UFloat)],
  candidate : Array[(String, UFloat)],
  nominal_tolerance : Double,
  std_dev_tolerance : Double,
) -> Result[UncertaintyDiffReport, UncertaintyError] {
  if nominal_tolerance < 0.0 || std_dev_tolerance < 0.0 {
    return Err(
      DomainError("compare_ufloats", "tolerances must be non-negative"),
    )
  }
  if baseline.length() != candidate.length() {
    return Err(
      DimensionMismatch(
        "baseline has \{baseline.length()} entries, candidate has \{candidate.length()}",
      ),
    )
  }
  let entries : Array[UFloatDiffEntry] = []
  let mut max_nom = 0.0
  let mut max_sd = 0.0
  let mut all_ok = true
  for i in 0..<baseline.length() {
    let (bn, bu) = baseline[i]
    let (cn, cu) = candidate[i]
    if bn != cn {
      return Err(
        DimensionMismatch(
          "entry \{i} name mismatch: baseline '\{bn}' vs candidate '\{cn}'",
        ),
      )
    }
    let dn = (bu.nominal_value() - cu.nominal_value()).abs()
    let ds = (bu.std_dev() - cu.std_dev()).abs()
    if dn > max_nom {
      max_nom = dn
    }
    if ds > max_sd {
      max_sd = ds
    }
    let ok = dn <= nominal_tolerance && ds <= std_dev_tolerance
    if !ok {
      all_ok = false
    }
    entries.push({
      name: bn,
      baseline_nominal: bu.nominal_value(),
      candidate_nominal: cu.nominal_value(),
      nominal_diff: dn,
      baseline_std_dev: bu.std_dev(),
      candidate_std_dev: cu.std_dev(),
      std_dev_diff: ds,
      within_tolerance: ok,
    })
  }
  Ok({
    within_tolerance: all_ok,
    nominal_tolerance,
    std_dev_tolerance,
    max_nominal_diff: max_nom,
    max_std_dev_diff: max_sd,
    entries,
  })
}
