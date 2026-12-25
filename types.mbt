///|
/// Unique deterministic identifier for an independent uncertain source variable.
#derive(Debug, Eq, Compare, Hash, ToJson)
pub(all) struct VarId {
  id : Int32
}

///|
pub impl Show for VarId with fn output(self, logger) {
  logger.write_string("Var(")
  logger.write_string(self.id.to_string())
  logger.write_char(')')
}

///|
/// Metadata for an independent primitive uncertain variable.
#derive(Debug, Eq, ToJson)
pub(all) struct SourceVar {
  id : VarId
  nominal : Double
  std_dev : Double
  tag : String?
}

///|
/// A single partial-derivative entry in the affine expansion of a `UFloat`.
#derive(Debug, Eq, ToJson)
pub(all) struct DerivTerm {
  source : SourceVar
  deriv : Double
}

///|
/// Linear error-propagating number (`AffineScalarFunc` / `UFloat` from `lmfit/uncertainties`).
///
/// Represents a quantity $y = y_0 + \sum_i \frac{\partial y}{\partial x_i} (x_i - x_{i,0})$,
/// tracking exact first-order sensitivities to every independent `SourceVar` so correlations
/// between derived quantities are preserved and exact cancellations (`x - x == 0 ± 0`,
/// `x / x == 1 ± 0`) hold automatically.
pub struct UFloat {
  priv nominal : Double
  priv terms : Map[VarId, DerivTerm]
}

///|
/// Structured error diagnostics for invalid inputs, domain/singularity violations,
/// non-PSD covariance matrices, parsing failures, and expression evaluation errors.
#derive(Debug, Eq, ToJson)
pub(all) enum UncertaintyError {
  NegativeStdDev(Double)
  NonFiniteValue(String)
  DomainError(String, String)
  DerivativeSingularity(String, Double, String)
  DimensionMismatch(String)
  AsymmetricMatrix(Int32, Int32, Double)
  NotPositiveSemiDefinite(Double)
  InvalidCorrelationMatrix(String)
  ZeroStdDev(String)
  DivisionByZero(String)
  ParseError(String)
  EvalError(String)
  SingularSystem(String)
}

///|
pub impl Show for UncertaintyError with fn output(self, logger) {
  match self {
    NegativeStdDev(v) =>
      logger.write_string("NegativeStdDev: std_dev must be >= 0, got \{v}")
    NonFiniteValue(msg) => logger.write_string("NonFiniteValue: \{msg}")
    DomainError(fn_name, msg) =>
      logger.write_string("DomainError(\{fn_name}): \{msg}")
    DerivativeSingularity(fn_name, at, msg) =>
      logger.write_string("DerivativeSingularity(\{fn_name} at \{at}): \{msg}")
    DimensionMismatch(msg) => logger.write_string("DimensionMismatch: \{msg}")
    AsymmetricMatrix(i, j, diff) =>
      logger.write_string(
        "AsymmetricMatrix: |M[\{i}][\{j}] - M[\{j}][\{i}]| = \{diff}",
      )
    NotPositiveSemiDefinite(min_eig) =>
      logger.write_string(
        "NotPositiveSemiDefinite: minimum eigenvalue = \{min_eig}",
      )
    InvalidCorrelationMatrix(msg) =>
      logger.write_string("InvalidCorrelationMatrix: \{msg}")
    ZeroStdDev(msg) => logger.write_string("ZeroStdDev: \{msg}")
    DivisionByZero(msg) => logger.write_string("DivisionByZero: \{msg}")
    ParseError(msg) => logger.write_string("ParseError: \{msg}")
    EvalError(msg) => logger.write_string("EvalError: \{msg}")
    SingularSystem(msg) => logger.write_string("SingularSystem: \{msg}")
  }
}

///|
/// Output notation style for `format_ufloat`.
#derive(Debug, Eq, ToJson)
pub(all) enum FormatStyle {
  PlusMinus
  PlusMinusUnicode
  Short
  Latex
}

///|
/// Per-source-variable error contribution entry returned by `error_components`.
#derive(Debug, Eq, ToJson)
pub(all) struct ErrorComponentEntry {
  var_id : VarId
  tag : String?
  derivative : Double
  source_std_dev : Double
  contribution : Double
  variance_contribution : Double
  variance_share : Double
}

///|
/// Aggregated error budget entry grouped by source tag (or `Var(id)` if untagged).
#derive(Debug, Eq, ToJson)
pub(all) struct TagBudgetEntry {
  label : String
  contribution : Double
  variance_contribution : Double
  variance_share : Double
  cumulative_share : Double
  var_count : Int32
}

///|
/// Complete ranked Pareto error budget breakdown for a `UFloat`.
#derive(Debug, Eq, ToJson)
pub(all) struct ErrorBudget {
  title : String
  nominal : Double
  std_dev : Double
  variance : Double
  relative_std_dev : Double?
  entries : Array[TagBudgetEntry]
  sum_variance_shares : Double
}

///|
/// Result of weighted or ordinary linear regression $y = a + b x$ with correlated
/// uncertainty parameters (`slope` and `intercept` share their analytical covariance).
pub(all) struct LinearFitResult {
  slope : UFloat
  intercept : UFloat
  cov_slope_intercept : Double
  corr_slope_intercept : Double
  chi2 : Double
  dof : Int32
  reduced_chi2 : Double
}

///|
/// Independent mathematical audit certificate verifying variance additivity,
/// covariance symmetry & PSD, Cauchy-Schwarz correlation bounds, cancellation
/// invariants, and optional finite-difference Jacobian agreement.
#derive(Debug, Eq, ToJson)
pub(all) struct UncertaintyAuditCertificate {
  certified : Bool
  output_count : Int32
  source_count : Int32
  max_variance_additivity_error : Double
  max_covariance_asymmetry : Double
  min_covariance_eigenvalue : Double
  max_abs_correlation : Double
  cancellation_sub_max_std : Double
  cancellation_div_max_std : Double
  finite_diff_checked : Bool
  max_finite_diff_grad_error : Double
  max_finite_diff_std_error : Double
  violations : Array[String]
}

///|
/// Snapshot diff entry comparing baseline and candidate `UFloat` outputs.
#derive(Debug, Eq, ToJson)
pub(all) struct UFloatDiffEntry {
  name : String
  baseline_nominal : Double
  candidate_nominal : Double
  nominal_diff : Double
  baseline_std_dev : Double
  candidate_std_dev : Double
  std_dev_diff : Double
  within_tolerance : Bool
}

///|
/// Structured regression diff across a named set of uncertain outputs.
#derive(Debug, Eq, ToJson)
pub(all) struct UncertaintyDiffReport {
  within_tolerance : Bool
  nominal_tolerance : Double
  std_dev_tolerance : Double
  max_nominal_diff : Double
  max_std_dev_diff : Double
  entries : Array[UFloatDiffEntry]
}
