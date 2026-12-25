///|
/// White-box tests for internal numerical invariants:
/// 1. Cyclic Jacobi symmetric eigendecomposition orthogonality (V^T V = I) & reconstruction (V diag(L) V^T = A)
/// 2. Zero-derivative map pruning invariant
/// 3. Special-function continuity across branch switching boundaries (erf at 1.5, gamma at 0.5, digamma at 0.5 & 10.0)
test "wb: Jacobi eigendecomposition orthogonality and reconstruction on dense & singular matrices" {
  let mats = [
    // Dense 4x4 symmetric positive definite
    [
      [4.0, 1.2, -0.5, 0.8],
      [1.2, 3.5, 0.9, -0.4],
      [-0.5, 0.9, 2.8, 1.1],
      [0.8, -0.4, 1.1, 5.0],
    ],
    // Rank-1 singular 3x3 PSD matrix (v * v^T with v = [1, 2, -1])
    [[1.0, 2.0, -1.0], [2.0, 4.0, -2.0], [-1.0, -2.0, 1.0]],
    // Repeated eigenvalues (identity scaled)
    [[2.5, 0.0, 0.0], [0.0, 2.5, 0.0], [0.0, 0.0, 2.5]],
  ]
  for mat in mats {
    let n = mat.length()
    let (evals, evecs) = jacobi_symmetric_eigen(mat)
    assert_eq(evals.length(), n)

    // Eigenvalues sorted descending
    for k in 1..<n {
      assert_true(evals[k - 1] >= evals[k] - 1.0e-14)
    }

    // Check V^T V = I
    for i in 0..<n {
      for j in 0..<n {
        let mut dot = 0.0
        for r in 0..<n {
          dot += evecs[r][i] * evecs[r][j]
        }
        let target = if i == j { 1.0 } else { 0.0 }
        assert_true((dot - target).abs() < 1.0e-12)
      }
    }

    // Check V * diag(evals) * V^T == mat
    for i in 0..<n {
      for j in 0..<n {
        let mut sum = 0.0
        for k in 0..<n {
          sum += evecs[i][k] * evals[k] * evecs[j][k]
        }
        assert_true((sum - mat[i][j]).abs() < 1.0e-12)
      }
    }
  }
}

///|
test "wb: special function branch boundary smoothness (erf @1.5, gamma @0.5, digamma @0.5 & 10.0)" {
  // erf / erfc continuity across x = 1.5 switching point
  let e_lo = erf_f64(1.499999)
  let e_hi = erf_f64(1.500001)
  assert_true((e_hi - e_lo).abs() < 5.0e-7)
  let ec_lo = erfc_f64(1.499999)
  let ec_hi = erfc_f64(1.500001)
  assert_true((ec_hi - ec_lo).abs() < 5.0e-7)
  assert_true((erf_f64(1.5) + erfc_f64(1.5) - 1.0).abs() < 1.0e-15)

  // gamma continuity across x = 0.5 reflection boundary
  let g_lo = gamma_f64(0.4999999).unwrap()
  let g_hi = gamma_f64(0.5000001).unwrap()
  assert_true((g_hi - g_lo).abs() < 1.0e-6)

  // digamma continuity across x = 0.5 and x = 10.0 boundaries
  let d_lo = digamma_f64(0.4999999).unwrap()
  let d_hi = digamma_f64(0.5000001).unwrap()
  assert_true((d_hi - d_lo).abs() < 2.0e-6)

  let d10_lo = digamma_f64(9.999999).unwrap()
  let d10_hi = digamma_f64(10.000001).unwrap()
  assert_true((d10_hi - d10_lo).abs() < 1.0e-6)
}

///|
test "wb: exact zero-term pruning keeps derivative maps canonical" {
  let x = ufloat(3.0, 0.2).unwrap()
  let y = ufloat(4.0, 0.3).unwrap()
  let z1 = x - x
  assert_eq(z1.terms.length(), 0)
  let z2 = x / x
  assert_eq(z2.terms.length(), 0)
  let z3 = x + y - y - x
  assert_eq(z3.terms.length(), 0)
  let z4 = x.mul_scalar(0.0)
  assert_eq(z4.terms.length(), 0)
}
