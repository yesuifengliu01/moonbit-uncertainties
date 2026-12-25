///|
priv enum ExprToken {
  Num(Double)
  Ident(String)
  Plus
  Minus
  Star
  Slash
  Caret
  LParen
  RParen
  Comma
  Eof
}

///|
fn tokenize_expr(input : String) -> Result[Array[ExprToken], UncertaintyError] {
  let cs = chars_of(input)
  let n = cs.length()
  let out : Array[ExprToken] = []
  let mut i = 0
  while i < n {
    let c = cs[i]
    if c == ' ' || c == '\t' || c == '\r' || c == '\n' {
      i += 1
    } else if c == '+' {
      out.push(Plus)
      i += 1
    } else if c == '-' {
      out.push(Minus)
      i += 1
    } else if c == '*' {
      if i + 1 < n && cs[i + 1] == '*' {
        out.push(Caret)
        i += 2
      } else {
        out.push(Star)
        i += 1
      }
    } else if c == '/' {
      out.push(Slash)
      i += 1
    } else if c == '^' {
      out.push(Caret)
      i += 1
    } else if c == '(' {
      out.push(LParen)
      i += 1
    } else if c == ')' {
      out.push(RParen)
      i += 1
    } else if c == ',' {
      out.push(Comma)
      i += 1
    } else if (c >= '0' && c <= '9') || c == '.' {
      let start = i
      while i < n && ((cs[i] >= '0' && cs[i] <= '9') || cs[i] == '.') {
        i += 1
      }
      if i < n && (cs[i] == 'e' || cs[i] == 'E') {
        i += 1
        if i < n && (cs[i] == '+' || cs[i] == '-') {
          i += 1
        }
        while i < n && cs[i] >= '0' && cs[i] <= '9' {
          i += 1
        }
      }
      let tok = slice_chars(cs, start, i)
      let v = @strings.parse_double(tok) catch {
        _ => return Err(EvalError("invalid number literal '\{tok}'"))
      }
      if !v.is_finite() {
        return Err(EvalError("non-finite number literal '\{tok}'"))
      }
      out.push(Num(v))
    } else if (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_' {
      let start = i
      while i < n &&
            (
              (cs[i] >= 'a' && cs[i] <= 'z') ||
              (cs[i] >= 'A' && cs[i] <= 'Z') ||
              (cs[i] >= '0' && cs[i] <= '9') ||
              cs[i] == '_'
            ) {
        i += 1
      }
      out.push(Ident(slice_chars(cs, start, i)))
    } else {
      return Err(EvalError("unexpected character '\{c}' in expression"))
    }
  }
  out.push(Eof)
  Ok(out)
}

///|
priv struct ExprParser {
  tokens : Array[ExprToken]
  mut pos : Int32
  env : Map[String, UFloat]
}

///|
fn ExprParser::peek(self : ExprParser) -> ExprToken {
  self.tokens[self.pos]
}

///|
fn ExprParser::advance(self : ExprParser) -> ExprToken {
  let t = self.tokens[self.pos]
  if self.pos + 1 < self.tokens.length() {
    self.pos += 1
  }
  t
}

///|
fn eval_builtin_fn(
  name : String,
  args : Array[UFloat],
) -> Result[UFloat, UncertaintyError] {
  match name {
    "sqrt" =>
      if args.length() == 1 {
        sqrt(args[0])
      } else {
        Err(EvalError("sqrt expects 1 argument"))
      }
    "exp" =>
      if args.length() == 1 {
        Ok(exp(args[0]))
      } else {
        Err(EvalError("exp expects 1 argument"))
      }
    "expm1" =>
      if args.length() == 1 {
        Ok(expm1(args[0]))
      } else {
        Err(EvalError("expm1 expects 1 argument"))
      }
    "log" | "ln" =>
      if args.length() == 1 {
        log(args[0])
      } else if args.length() == 2 {
        log_base(args[0], args[1])
      } else {
        Err(EvalError("log expects 1 or 2 arguments"))
      }
    "log10" =>
      if args.length() == 1 {
        log10(args[0])
      } else {
        Err(EvalError("log10 expects 1 argument"))
      }
    "log2" =>
      if args.length() == 1 {
        log2(args[0])
      } else {
        Err(EvalError("log2 expects 1 argument"))
      }
    "log1p" =>
      if args.length() == 1 {
        log1p(args[0])
      } else {
        Err(EvalError("log1p expects 1 argument"))
      }
    "sin" =>
      if args.length() == 1 {
        Ok(sin(args[0]))
      } else {
        Err(EvalError("sin expects 1 argument"))
      }
    "cos" =>
      if args.length() == 1 {
        Ok(cos(args[0]))
      } else {
        Err(EvalError("cos expects 1 argument"))
      }
    "tan" =>
      if args.length() == 1 {
        tan(args[0])
      } else {
        Err(EvalError("tan expects 1 argument"))
      }
    "asin" =>
      if args.length() == 1 {
        asin(args[0])
      } else {
        Err(EvalError("asin expects 1 argument"))
      }
    "acos" =>
      if args.length() == 1 {
        acos(args[0])
      } else {
        Err(EvalError("acos expects 1 argument"))
      }
    "atan" =>
      if args.length() == 1 {
        Ok(atan(args[0]))
      } else {
        Err(EvalError("atan expects 1 argument"))
      }
    "atan2" =>
      if args.length() == 2 {
        atan2(args[0], args[1])
      } else {
        Err(EvalError("atan2 expects 2 arguments"))
      }
    "sinh" =>
      if args.length() == 1 {
        Ok(sinh(args[0]))
      } else {
        Err(EvalError("sinh expects 1 argument"))
      }
    "cosh" =>
      if args.length() == 1 {
        Ok(cosh(args[0]))
      } else {
        Err(EvalError("cosh expects 1 argument"))
      }
    "tanh" =>
      if args.length() == 1 {
        Ok(tanh(args[0]))
      } else {
        Err(EvalError("tanh expects 1 argument"))
      }
    "asinh" =>
      if args.length() == 1 {
        Ok(asinh(args[0]))
      } else {
        Err(EvalError("asinh expects 1 argument"))
      }
    "acosh" =>
      if args.length() == 1 {
        acosh(args[0])
      } else {
        Err(EvalError("acosh expects 1 argument"))
      }
    "atanh" =>
      if args.length() == 1 {
        atanh(args[0])
      } else {
        Err(EvalError("atanh expects 1 argument"))
      }
    "hypot" =>
      if args.length() == 2 {
        hypot(args[0], args[1])
      } else if args.length() >= 1 {
        hypot_n(args)
      } else {
        Err(EvalError("hypot expects at least 1 argument"))
      }
    "fabs" | "abs" =>
      if args.length() == 1 {
        Ok(fabs(args[0]))
      } else {
        Err(EvalError("fabs expects 1 argument"))
      }
    "degrees" =>
      if args.length() == 1 {
        Ok(degrees(args[0]))
      } else {
        Err(EvalError("degrees expects 1 argument"))
      }
    "radians" =>
      if args.length() == 1 {
        Ok(radians(args[0]))
      } else {
        Err(EvalError("radians expects 1 argument"))
      }
    "erf" =>
      if args.length() == 1 {
        Ok(erf(args[0]))
      } else {
        Err(EvalError("erf expects 1 argument"))
      }
    "erfc" =>
      if args.length() == 1 {
        Ok(erfc(args[0]))
      } else {
        Err(EvalError("erfc expects 1 argument"))
      }
    "gamma" =>
      if args.length() == 1 {
        gamma(args[0])
      } else {
        Err(EvalError("gamma expects 1 argument"))
      }
    "lgamma" =>
      if args.length() == 1 {
        lgamma(args[0])
      } else {
        Err(EvalError("lgamma expects 1 argument"))
      }
    "pow" =>
      if args.length() == 2 {
        pow(args[0], args[1])
      } else {
        Err(EvalError("pow expects 2 arguments"))
      }
    _ => Err(EvalError("unknown function '\{name}'"))
  }
}

///|
fn ExprParser::parse_add(self : ExprParser) -> Result[UFloat, UncertaintyError] {
  let mut lhs = match self.parse_mul() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  while true {
    match self.peek() {
      Plus => {
        ignore(self.advance())
        let rhs = match self.parse_mul() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        lhs = lhs + rhs
      }
      Minus => {
        ignore(self.advance())
        let rhs = match self.parse_mul() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        lhs = lhs - rhs
      }
      _ => break
    }
  }
  Ok(lhs)
}

///|
fn ExprParser::parse_mul(self : ExprParser) -> Result[UFloat, UncertaintyError] {
  let mut lhs = match self.parse_unary() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  while true {
    match self.peek() {
      Star => {
        ignore(self.advance())
        let rhs = match self.parse_unary() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        lhs = lhs * rhs
      }
      Slash => {
        ignore(self.advance())
        let rhs = match self.parse_unary() {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        lhs = match checked_div(lhs, rhs) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
      }
      _ => break
    }
  }
  Ok(lhs)
}

///|
fn ExprParser::parse_unary(
  self : ExprParser,
) -> Result[UFloat, UncertaintyError] {
  match self.peek() {
    Plus => {
      ignore(self.advance())
      self.parse_unary()
    }
    Minus => {
      ignore(self.advance())
      match self.parse_unary() {
        Ok(v) => Ok(-v)
        Err(e) => Err(e)
      }
    }
    _ => self.parse_power()
  }
}

///|
fn ExprParser::parse_power(
  self : ExprParser,
) -> Result[UFloat, UncertaintyError] {
  let base = match self.parse_primary() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match self.peek() {
    Caret => {
      ignore(self.advance())
      let exp_val = match self.parse_unary() {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      pow(base, exp_val)
    }
    _ => Ok(base)
  }
}

///|
fn ExprParser::parse_primary(
  self : ExprParser,
) -> Result[UFloat, UncertaintyError] {
  match self.peek() {
    Num(v) => {
      ignore(self.advance())
      Ok(constant(v))
    }
    LParen => {
      ignore(self.advance())
      let inner = match self.parse_add() {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      match self.peek() {
        RParen => {
          ignore(self.advance())
          Ok(inner)
        }
        _ => Err(EvalError("expected closing ')'"))
      }
    }
    Ident(name) => {
      ignore(self.advance())
      match self.peek() {
        LParen => {
          ignore(self.advance())
          let args : Array[UFloat] = []
          match self.peek() {
            RParen => ignore(self.advance())
            _ =>
              while true {
                let arg = match self.parse_add() {
                  Ok(v) => v
                  Err(e) => return Err(e)
                }
                args.push(arg)
                match self.peek() {
                  Comma => ignore(self.advance())
                  RParen => {
                    ignore(self.advance())
                    break
                  }
                  _ =>
                    return Err(
                      EvalError("expected ',' or ')' in call to '\{name}'"),
                    )
                }
              }
          }
          eval_builtin_fn(name, args)
        }
        _ =>
          match self.env.get(name) {
            Some(u) => Ok(u)
            None =>
              if name == "pi" || name == "PI" {
                Ok(constant(@math.PI))
              } else if name == "e" || name == "E" {
                Ok(constant(@math.exp(1.0)))
              } else {
                Err(EvalError("undefined variable '\{name}'"))
              }
          }
      }
    }
    _ => Err(EvalError("unexpected token in expression"))
  }
}

///|
/// Evaluate a mathematical expression string with `UFloat` bindings, supporting
/// `+`, `-`, `*`, `/`, `^`/`**`, parentheses, constants `pi`/`e`, and all `umath` functions.
pub fn eval_expression(
  expr : String,
  env : Map[String, UFloat],
) -> Result[UFloat, UncertaintyError] {
  let trimmed = trim_ws(expr)
  if trimmed.is_empty() {
    return Err(EvalError("empty expression"))
  }
  let tokens = match tokenize_expr(trimmed) {
    Ok(ts) => ts
    Err(e) => return Err(e)
  }
  let parser : ExprParser = { tokens, pos: 0, env, }
  let result = match parser.parse_add() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match parser.peek() {
    Eof => Ok(result)
    _ => Err(EvalError("unexpected trailing token in expression '\{trimmed}'"))
  }
}

///|
/// Evaluated problem specification result from `eval_problem_json`.
pub(all) struct ProblemEvalResult {
  title : String
  names : Array[String]
  values : Array[UFloat]
  budgets : Array[ErrorBudget]
  covariance : Array[Array[Double]]
  correlation : Array[Array[Double]]?
  audit : UncertaintyAuditCertificate
}

///|
fn json_get_obj(
  j : Json,
  ctx : String,
) -> Result[Map[String, Json], UncertaintyError] {
  match j {
    Object(m) => Ok(m)
    _ => Err(ParseError("\{ctx} must be a JSON object"))
  }
}

///|
fn json_get_arr(
  j : Json,
  ctx : String,
) -> Result[Array[Json], UncertaintyError] {
  match j {
    Array(a) => Ok(a)
    _ => Err(ParseError("\{ctx} must be a JSON array"))
  }
}

///|
fn json_get_str(j : Json, ctx : String) -> Result[String, UncertaintyError] {
  match j {
    String(s) => Ok(s)
    _ => Err(ParseError("\{ctx} must be a JSON string"))
  }
}

///|
fn json_get_num(j : Json, ctx : String) -> Result[Double, UncertaintyError] {
  match j {
    Number(v, ..) =>
      if v.is_finite() {
        Ok(v)
      } else {
        Err(NonFiniteValue("\{ctx} must be finite"))
      }
    _ => Err(ParseError("\{ctx} must be a JSON number"))
  }
}

///|
fn json_parse_matrix(
  j : Json,
  ctx : String,
) -> Result[Array[Array[Double]], UncertaintyError] {
  let rows = match json_get_arr(j, ctx) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let mat : Array[Array[Double]] = []
  for r_idx in 0..<rows.length() {
    let cols = match json_get_arr(rows[r_idx], "\{ctx}[\{r_idx}]") {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    let row : Array[Double] = []
    for c_idx in 0..<cols.length() {
      let v = match json_get_num(cols[c_idx], "\{ctx}[\{r_idx}][\{c_idx}]") {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      row.push(v)
    }
    mat.push(row)
  }
  Ok(mat)
}

///|
/// Parse and evaluate a structured JSON uncertainty problem specification containing:
/// - `title`: optional problem title
/// - `variables`: array of `{ name, value }` (string parsed by `ufloat_fromstr`) or
///   `{ name, nominal, std_dev, tag? }`
/// - `correlated_groups`: optional array of `{ names, nominals, covariance }` or
///   `{ names, nominals, std_devs, correlation, tags? }`
/// - `expressions`: array of `{ name, expr }` evaluated in order (earlier results enter scope)
pub fn eval_problem_json(
  json_text : String,
) -> Result[ProblemEvalResult, UncertaintyError] {
  let root = @json.parse(json_text) catch {
    err => return Err(ParseError("invalid JSON: \{err}"))
  }
  let obj = match json_get_obj(root, "root") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let title = match obj.get("title") {
    Some(j) =>
      match json_get_str(j, "title") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
    None => "Uncertainty Model"
  }
  let env : Map[String, UFloat] = Map([])

  // 1. Independent variables
  match obj.get("variables") {
    Some(v_json) => {
      let arr = match json_get_arr(v_json, "variables") {
        Ok(a) => a
        Err(e) => return Err(e)
      }
      for idx in 0..<arr.length() {
        let vo = match json_get_obj(arr[idx], "variables[\{idx}]") {
          Ok(m) => m
          Err(e) => return Err(e)
        }
        let name = match vo.get("name") {
          Some(nj) =>
            match json_get_str(nj, "variables[\{idx}].name") {
              Ok(s) => s
              Err(e) => return Err(e)
            }
          None => return Err(ParseError("variables[\{idx}] missing 'name'"))
        }
        let tag : String? = match vo.get("tag") {
          Some(Null) | None => Some(name)
          Some(tj) =>
            match json_get_str(tj, "variables[\{idx}].tag") {
              Ok(s) => Some(s)
              Err(e) => return Err(e)
            }
        }
        let u = match vo.get("value") {
          Some(val_j) => {
            let s = match json_get_str(val_j, "variables[\{idx}].value") {
              Ok(st) => st
              Err(e) => return Err(e)
            }
            match tag {
              Some(t) =>
                match ufloat_fromstr(s, tag=t) {
                  Ok(uf) => uf
                  Err(e) => return Err(e)
                }
              None =>
                match ufloat_fromstr(s) {
                  Ok(uf) => uf
                  Err(e) => return Err(e)
                }
            }
          }
          None => {
            let nom = match vo.get("nominal") {
              Some(nj) =>
                match json_get_num(nj, "variables[\{idx}].nominal") {
                  Ok(v) => v
                  Err(e) => return Err(e)
                }
              None =>
                return Err(
                  ParseError("variables[\{idx}] requires 'value' or 'nominal'"),
                )
            }
            let sd = match vo.get("std_dev") {
              Some(sj) =>
                match json_get_num(sj, "variables[\{idx}].std_dev") {
                  Ok(v) => v
                  Err(e) => return Err(e)
                }
              None => 0.0
            }
            match tag {
              Some(t) =>
                match ufloat(nom, sd, tag=t) {
                  Ok(uf) => uf
                  Err(e) => return Err(e)
                }
              None =>
                match ufloat(nom, sd) {
                  Ok(uf) => uf
                  Err(e) => return Err(e)
                }
            }
          }
        }
        env[name] = u
      }
    }
    None => ()
  }

  // 2. Correlated variable groups
  match obj.get("correlated_groups") {
    Some(cg_json) => {
      let arr = match json_get_arr(cg_json, "correlated_groups") {
        Ok(a) => a
        Err(e) => return Err(e)
      }
      for g_idx in 0..<arr.length() {
        let go = match json_get_obj(arr[g_idx], "correlated_groups[\{g_idx}]") {
          Ok(m) => m
          Err(e) => return Err(e)
        }
        let names_j = match go.get("names") {
          Some(j) =>
            match json_get_arr(j, "correlated_groups[\{g_idx}].names") {
              Ok(a) => a
              Err(e) => return Err(e)
            }
          None =>
            return Err(
              ParseError("correlated_groups[\{g_idx}] missing 'names'"),
            )
        }
        let g_names : Array[String] = []
        for k in 0..<names_j.length() {
          match json_get_str(names_j[k], "names[\{k}]") {
            Ok(s) => g_names.push(s)
            Err(e) => return Err(e)
          }
        }
        let noms_j = match go.get("nominals") {
          Some(j) =>
            match json_get_arr(j, "correlated_groups[\{g_idx}].nominals") {
              Ok(a) => a
              Err(e) => return Err(e)
            }
          None =>
            return Err(
              ParseError("correlated_groups[\{g_idx}] missing 'nominals'"),
            )
        }
        let g_noms : Array[Double] = []
        for k in 0..<noms_j.length() {
          match json_get_num(noms_j[k], "nominals[\{k}]") {
            Ok(v) => g_noms.push(v)
            Err(e) => return Err(e)
          }
        }
        let g_tags : Array[String?] = match go.get("tags") {
          Some(tj) => {
            let ta = match json_get_arr(tj, "tags") {
              Ok(a) => a
              Err(e) => return Err(e)
            }
            let out : Array[String?] = []
            for k in 0..<ta.length() {
              match ta[k] {
                Null => out.push(None)
                String(s) => out.push(Some(s))
                _ => return Err(ParseError("tags[\{k}] must be string or null"))
              }
            }
            out
          }
          None =>
            Array::makei(g_names.length(), fn(k) {
              Some("\{g_names[k]}_mode\{k}")
            })
        }
        let uvars = match go.get("covariance") {
          Some(cov_j) => {
            let cov = match
              json_parse_matrix(cov_j, "correlated_groups[\{g_idx}].covariance") {
              Ok(m) => m
              Err(e) => return Err(e)
            }
            match correlated_values(g_noms, cov, tags=g_tags) {
              Ok(vs) => vs
              Err(e) => return Err(e)
            }
          }
          None =>
            match (go.get("std_devs"), go.get("correlation")) {
              (Some(sd_j), Some(corr_j)) => {
                let sda = match json_get_arr(sd_j, "std_devs") {
                  Ok(a) => a
                  Err(e) => return Err(e)
                }
                if sda.length() != g_noms.length() {
                  return Err(
                    DimensionMismatch("std_devs length != nominals length"),
                  )
                }
                let pairs : Array[(Double, Double)] = []
                for k in 0..<sda.length() {
                  let sv = match json_get_num(sda[k], "std_devs[\{k}]") {
                    Ok(v) => v
                    Err(e) => return Err(e)
                  }
                  pairs.push((g_noms[k], sv))
                }
                let corr = match json_parse_matrix(corr_j, "correlation") {
                  Ok(m) => m
                  Err(e) => return Err(e)
                }
                match correlated_values_norm(pairs, corr, tags=g_tags) {
                  Ok(vs) => vs
                  Err(e) => return Err(e)
                }
              }
              _ =>
                return Err(
                  ParseError(
                    "correlated_groups[\{g_idx}] requires 'covariance' or ('std_devs' + 'correlation')",
                  ),
                )
            }
        }
        if uvars.length() != g_names.length() {
          return Err(
            DimensionMismatch(
              "correlated group names length != variables length",
            ),
          )
        }
        for k in 0..<g_names.length() {
          env[g_names[k]] = uvars[k]
        }
      }
    }
    None => ()
  }

  // 3. Expressions
  let exprs_j = match obj.get("expressions") {
    Some(j) =>
      match json_get_arr(j, "expressions") {
        Ok(a) => a
        Err(e) => return Err(e)
      }
    None => return Err(ParseError("problem spec missing 'expressions' array"))
  }
  let names : Array[String] = []
  let values : Array[UFloat] = []
  let budgets : Array[ErrorBudget] = []
  for idx in 0..<exprs_j.length() {
    let eo = match json_get_obj(exprs_j[idx], "expressions[\{idx}]") {
      Ok(m) => m
      Err(e) => return Err(e)
    }
    let name = match eo.get("name") {
      Some(nj) =>
        match json_get_str(nj, "expressions[\{idx}].name") {
          Ok(s) => s
          Err(e) => return Err(e)
        }
      None => return Err(ParseError("expressions[\{idx}] missing 'name'"))
    }
    let expr = match eo.get("expr") {
      Some(ej) =>
        match json_get_str(ej, "expressions[\{idx}].expr") {
          Ok(s) => s
          Err(e) => return Err(e)
        }
      None => return Err(ParseError("expressions[\{idx}] missing 'expr'"))
    }
    let val = match eval_expression(expr, env) {
      Ok(u) => u
      Err(e) => return Err(e)
    }
    env[name] = val
    names.push(name)
    values.push(val)
    budgets.push(build_error_budget(name, val))
  }

  let cov = covariance_matrix(values)
  let corr : Array[Array[Double]]? = match correlation_matrix(values) {
    Ok(m) => Some(m)
    Err(_) => None
  }
  let audit = audit_uncertainties(values)
  Ok({
    title,
    names,
    values,
    budgets,
    covariance: cov,
    correlation: corr,
    audit,
  })
}
