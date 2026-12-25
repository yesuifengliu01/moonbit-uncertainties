///|
const SCHEMA_V1 : String = "moonbit.uncertainties.v1"

///|
fn strip_bom(text : String) -> String {
  if !text.is_empty() && text[0] == 0xFEFF {
    text.exact_view(start=1, end=text.length()).to_owned()
  } else {
    text
  }
}

///|
fn err_envelope(e : @uncertainties.UncertaintyError) -> Json {
  {
    "ok": ToJson::to_json(false),
    "schema": ToJson::to_json(SCHEMA_V1),
    "error": ToJson::to_json(e),
    "message": ToJson::to_json(Show::to_string(e)),
  }
}

///|
fn ufloat_detail_json(name : String, u : @uncertainties.UFloat) -> Json {
  {
    "name": ToJson::to_json(name),
    "nominal_value": ToJson::to_json(u.nominal_value()),
    "std_dev": ToJson::to_json(u.std_dev()),
    "variance": ToJson::to_json(u.variance()),
    "format_pm": ToJson::to_json(@uncertainties.format_pm(u)),
    "format_unicode": ToJson::to_json(@uncertainties.format_pm_unicode(u)),
    "format_short": ToJson::to_json(@uncertainties.format_short(u)),
    "format_latex": ToJson::to_json(@uncertainties.format_latex(u)),
    "error_components": ToJson::to_json(u.error_components()),
  }
}

///|
/// Parse an uncertainty string (e.g. `"1.23(4)e-5"`, `"1.23 +/- 0.04"`) and return versioned JSON.
#export_name("parse_ufloat_json")
pub fn parse_ufloat_json(text : String, implicit_last_digit : Bool) -> String {
  let clean = strip_bom(text)
  let out : Json = match
    @uncertainties.ufloat_fromstr(clean, implicit_last_digit~) {
    Err(e) => err_envelope(e)
    Ok(u) =>
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "value": ufloat_detail_json("parsed", u),
      }
  }
  out.stringify()
}

///|
/// Format `(nominal, std_dev)` across PDG / explicit precision styles.
/// Pass `sig_digits <= 0` for PDG auto rule; `sci_mode`: `0` = auto, `1` = scientific, `-1` = fixed.
#export_name("format_ufloat_json")
pub fn format_ufloat_json(
  nominal : Double,
  std_dev : Double,
  sig_digits : Int32,
  sci_mode : Int32,
) -> String {
  let out : Json = match @uncertainties.ufloat(nominal, std_dev) {
    Err(e) => err_envelope(e)
    Ok(u) => {
      let pm = if sig_digits > 0 && sci_mode != 0 {
        @uncertainties.format_pm(u, sig_digits~, scientific=sci_mode > 0)
      } else if sig_digits > 0 {
        @uncertainties.format_pm(u, sig_digits~)
      } else if sci_mode != 0 {
        @uncertainties.format_pm(u, scientific=sci_mode > 0)
      } else {
        @uncertainties.format_pm(u)
      }
      let uni = if sig_digits > 0 && sci_mode != 0 {
        @uncertainties.format_pm_unicode(
          u,
          sig_digits~,
          scientific=sci_mode > 0,
        )
      } else if sig_digits > 0 {
        @uncertainties.format_pm_unicode(u, sig_digits~)
      } else if sci_mode != 0 {
        @uncertainties.format_pm_unicode(u, scientific=sci_mode > 0)
      } else {
        @uncertainties.format_pm_unicode(u)
      }
      let sh = if sig_digits > 0 && sci_mode != 0 {
        @uncertainties.format_short(u, sig_digits~, scientific=sci_mode > 0)
      } else if sig_digits > 0 {
        @uncertainties.format_short(u, sig_digits~)
      } else if sci_mode != 0 {
        @uncertainties.format_short(u, scientific=sci_mode > 0)
      } else {
        @uncertainties.format_short(u)
      }
      let ltx = if sig_digits > 0 && sci_mode != 0 {
        @uncertainties.format_latex(u, sig_digits~, scientific=sci_mode > 0)
      } else if sig_digits > 0 {
        @uncertainties.format_latex(u, sig_digits~)
      } else if sci_mode != 0 {
        @uncertainties.format_latex(u, scientific=sci_mode > 0)
      } else {
        @uncertainties.format_latex(u)
      }
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "nominal_value": ToJson::to_json(nominal),
        "std_dev": ToJson::to_json(std_dev),
        "pm": ToJson::to_json(pm),
        "unicode": ToJson::to_json(uni),
        "short": ToJson::to_json(sh),
        "latex": ToJson::to_json(ltx),
      }
    }
  }
  out.stringify()
}

///|
/// Evaluate a JSON uncertainty problem specification with full covariance & audit certificate.
#export_name("eval_problem_json")
pub fn eval_problem_json_api(spec_json : String) -> String {
  let clean = strip_bom(spec_json)
  let out : Json = match @uncertainties.eval_problem_json(clean) {
    Err(e) => err_envelope(e)
    Ok(res) => {
      let vals_j : Array[Json] = []
      for i in 0..<res.names.length() {
        vals_j.push(ufloat_detail_json(res.names[i], res.values[i]))
      }
      let corr_j : Json = match res.correlation {
        Some(m) => ToJson::to_json(m)
        None => Json::null()
      }
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "title": ToJson::to_json(res.title),
        "results": Json::array(vals_j),
        "covariance_matrix": ToJson::to_json(res.covariance),
        "correlation_matrix": corr_j,
        "budgets": ToJson::to_json(res.budgets),
        "audit": ToJson::to_json(res.audit),
      }
    }
  }
  out.stringify()
}

///|
/// Compute ranked Pareto error budget for a target expression in a JSON problem specification.
#export_name("budget_problem_json")
pub fn budget_problem_json_api(
  spec_json : String,
  target_name : String,
) -> String {
  let clean = strip_bom(spec_json)
  let out : Json = match @uncertainties.eval_problem_json(clean) {
    Err(e) => err_envelope(e)
    Ok(res) =>
      if res.names.is_empty() {
        err_envelope(
          @uncertainties.EvalError("no expressions defined in problem spec"),
        )
      } else {
        let mut idx = 0
        let mut found = target_name.is_empty()
        if !target_name.is_empty() {
          for i in 0..<res.names.length() {
            if res.names[i] == target_name {
              idx = i
              found = true
              break
            }
          }
        }
        if !found {
          err_envelope(
            @uncertainties.EvalError(
              "expression '\{target_name}' not found in problem spec",
            ),
          )
        } else {
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "title": ToJson::to_json(res.title),
            "target": ToJson::to_json(res.names[idx]),
            "value": ufloat_detail_json(res.names[idx], res.values[idx]),
            "budget": ToJson::to_json(res.budgets[idx]),
            "audit": ToJson::to_json(res.audit),
          }
        }
      }
  }
  out.stringify()
}

///|
/// Construct correlated variables from a covariance or correlation JSON spec and verify round-trip covariance.
#export_name("correlate_json")
pub fn correlate_json_api(spec_json : String) -> String {
  let clean = strip_bom(spec_json)
  let root = @json.parse(clean) catch {
    err =>
      return err_envelope(@uncertainties.ParseError("invalid JSON: \{err}")).stringify()
  }
  let obj = match root {
    Object(m) => m
    _ =>
      return err_envelope(
        @uncertainties.ParseError("root must be a JSON object"),
      ).stringify()
  }
  let noms : Array[Double] = []
  match obj.get("nominals") {
    Some(Array(arr)) =>
      for j in arr {
        match j {
          Number(v, ..) => noms.push(v)
          _ =>
            return err_envelope(
              @uncertainties.ParseError("nominals must contain numbers"),
            ).stringify()
        }
      }
    _ =>
      return err_envelope(@uncertainties.ParseError("missing 'nominals' array")).stringify()
  }
  let parse_mat = fn(
    j : Json,
  ) -> Result[Array[Array[Double]], @uncertainties.UncertaintyError] {
    match j {
      Array(rows) => {
        let out : Array[Array[Double]] = []
        for r in rows {
          match r {
            Array(cols) => {
              let row : Array[Double] = []
              for c in cols {
                match c {
                  Number(v, ..) => row.push(v)
                  _ =>
                    return Err(
                      @uncertainties.ParseError(
                        "matrix entries must be numbers",
                      ),
                    )
                }
              }
              out.push(row)
            }
            _ =>
              return Err(@uncertainties.ParseError("matrix must be 2D array"))
          }
        }
        Ok(out)
      }
      _ => Err(@uncertainties.ParseError("matrix must be 2D array"))
    }
  }
  let vars_res = match obj.get("covariance") {
    Some(cov_j) =>
      match parse_mat(cov_j) {
        Ok(cov) => @uncertainties.correlated_values(noms, cov)
        Err(e) => Err(e)
      }
    None =>
      match (obj.get("std_devs"), obj.get("correlation")) {
        (Some(Array(sd_arr)), Some(corr_j)) =>
          if sd_arr.length() != noms.length() {
            Err(
              @uncertainties.DimensionMismatch(
                "std_devs length != nominals length",
              ),
            )
          } else {
            let pairs : Array[(Double, Double)] = []
            let mut ok_sd = true
            for i in 0..<sd_arr.length() {
              match sd_arr[i] {
                Number(s, ..) => pairs.push((noms[i], s))
                _ => ok_sd = false
              }
            }
            if !ok_sd {
              Err(@uncertainties.ParseError("std_devs must contain numbers"))
            } else {
              match parse_mat(corr_j) {
                Ok(corr) => @uncertainties.correlated_values_norm(pairs, corr)
                Err(e) => Err(e)
              }
            }
          }
        _ =>
          Err(
            @uncertainties.ParseError(
              "requires 'covariance' or ('std_devs' + 'correlation')",
            ),
          )
      }
  }
  let out : Json = match vars_res {
    Err(e) => err_envelope(e)
    Ok(vs) => {
      let names_j : Array[Json] = []
      for i in 0..<vs.length() {
        names_j.push(ufloat_detail_json("x\{i}", vs[i]))
      }
      let cov_out = @uncertainties.covariance_matrix(vs)
      let corr_out : Json = match @uncertainties.correlation_matrix(vs) {
        Ok(m) => ToJson::to_json(m)
        Err(_) => Json::null()
      }
      let audit = @uncertainties.audit_uncertainties(vs)
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "variables": Json::array(names_j),
        "covariance_matrix": ToJson::to_json(cov_out),
        "correlation_matrix": corr_out,
        "audit": ToJson::to_json(audit),
      }
    }
  }
  out.stringify()
}

///|
/// Run independent uncertainty audit on a JSON problem specification.
#export_name("audit_problem_json")
pub fn audit_problem_json_api(spec_json : String) -> String {
  let clean = strip_bom(spec_json)
  let out : Json = match @uncertainties.eval_problem_json(clean) {
    Err(e) => err_envelope(e)
    Ok(res) =>
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "title": ToJson::to_json(res.title),
        "audit": ToJson::to_json(res.audit),
      }
  }
  out.stringify()
}

///|
/// Compare two JSON problem specifications with explicit nominal and std_dev tolerances.
#export_name("diff_problems_json")
pub fn diff_problems_json_api(
  baseline_json : String,
  candidate_json : String,
  nom_tol : Double,
  std_tol : Double,
) -> String {
  let out : Json = match
    @uncertainties.eval_problem_json(strip_bom(baseline_json)) {
    Err(e) => err_envelope(e)
    Ok(base) =>
      match @uncertainties.eval_problem_json(strip_bom(candidate_json)) {
        Err(e) => err_envelope(e)
        Ok(cand) => {
          let b_pairs : Array[(String, @uncertainties.UFloat)] = Array::makei(
            base.names.length(),
            fn(i) { (base.names[i], base.values[i]) },
          )
          let c_pairs : Array[(String, @uncertainties.UFloat)] = Array::makei(
            cand.names.length(),
            fn(i) { (cand.names[i], cand.values[i]) },
          )
          match
            @uncertainties.compare_ufloats(b_pairs, c_pairs, nom_tol, std_tol) {
            Err(e) => err_envelope(e)
            Ok(diff) =>
              {
                "ok": ToJson::to_json(true),
                "schema": ToJson::to_json(SCHEMA_V1),
                "diff": ToJson::to_json(diff),
              }
          }
        }
      }
  }
  out.stringify()
}

///|
/// Render a standalone Pareto Error Budget SVG from a JSON problem specification.
#export_name("render_svg_from_spec")
pub fn render_svg_from_spec(spec_json : String, target_name : String) -> String {
  let clean = strip_bom(spec_json)
  match @uncertainties.eval_problem_json(clean) {
    Err(e) => err_envelope(e).stringify()
    Ok(res) =>
      if res.names.is_empty() {
        err_envelope(
          @uncertainties.EvalError("no expressions defined in problem spec"),
        ).stringify()
      } else {
        let mut idx = 0
        let mut found = target_name.is_empty()
        if !target_name.is_empty() {
          for i in 0..<res.names.length() {
            if res.names[i] == target_name {
              idx = i
              found = true
              break
            }
          }
        }
        if !found {
          err_envelope(
            @uncertainties.EvalError(
              "expression '\{target_name}' not found in problem spec",
            ),
          ).stringify()
        } else {
          let label = "\{res.title} — \{res.names[idx]}"
          @uncertainties.render_error_budget_svg(label, res.values[idx])
        }
      }
  }
}
