// Project configuration: `.moonbibguard.json`.
//
// The config file is optional. Parse failures never abort a run: the caller
// gets the defaults plus a message to print, so a typo in the config cannot
// take down CI.

///|
/// Per-rule override: `"off"` drops the diagnostic, `"error" | "warning" |
/// "info"` rewrites its severity.
pub(all) struct Config {
  rules : Map[String, String]
  format : String
  strict : Bool
  bib : String
  ignore : Array[String]
}

///|
pub fn default_config() -> Config {
  { rules: Map([]), format: "", strict: false, bib: "", ignore: [], }
}

///|
/// `*` matches within one path segment, `**` crosses segments, `?` is one
/// character. Backslashes in the pattern are normalised to `/`.
pub fn glob_match(pattern : String, text : String) -> Bool {
  glob_here(pattern.to_array(), text.to_array(), 0, 0)
}

///|
fn glob_here(p : Array[Char], t : Array[Char], pi : Int32, ti : Int32) -> Bool {
  let pn = p.length()
  let tn = t.length()
  if pi >= pn {
    return ti >= tn
  }
  if p[pi] == '*' {
    let double = pi + 1 < pn && p[pi + 1] == '*'
    let next = if double { pi + 2 } else { pi + 1 }
    // `**/x` should also match a bare `x`, so the slash may be skipped.
    let skip_slash = double && next < pn && p[next] == '/'
    let mut k = ti
    while k <= tn {
      if glob_here(p, t, next, k) {
        return true
      }
      if skip_slash && glob_here(p, t, next + 1, k) {
        return true
      }
      if k < tn && !double && t[k] == '/' {
        return false
      }
      k = k + 1
    }
    return false
  }
  if ti >= tn {
    return false
  }
  if p[pi] == '?' || p[pi] == t[ti] {
    return glob_here(p, t, pi + 1, ti + 1)
  }
  false
}

///|
fn normalize_pattern(pattern : String) -> String {
  let sb = StringBuilder()
  for c in pattern {
    if c == '\\' {
      sb.write_char('/')
    } else {
      sb.write_char(c)
    }
  }
  slash_path(sb.to_string())
}

///|
/// True when `path` matches any ignore pattern. `path` is normalised the same
/// way diagnostics are, so `docs\legacy` and `docs/legacy` behave alike.
pub fn matches_ignore(path : String, patterns : Array[String]) -> Bool {
  let normalized = slash_path(path)
  for pattern in patterns {
    if glob_match(pattern, normalized) {
      return true
    }
  }
  false
}

///|
fn json_string_field(obj : Map[String, @json.Json], key : String) -> String? {
  match obj.get(key) {
    Some(@json.Json::String(s)) => Some(s)
    _ => None
  }
}

///|
fn json_bool_field(obj : Map[String, @json.Json], key : String) -> Bool? {
  match obj.get(key) {
    Some(@json.Json::True) => Some(true)
    Some(@json.Json::False) => Some(false)
    _ => None
  }
}

///|
/// Drops a leading UTF-8 BOM, which Windows editors and `Set-Content -Encoding
/// UTF8` add silently. Without this, a hand-written config would fail to parse.
fn strip_bom(text : String) -> String {
  let cs = text.to_array()
  if cs.length() > 0 && cs[0] == '\u{FEFF}' {
    slice_to_string(cs, 1, cs.length())
  } else {
    text
  }
}

///|
/// Parses `.moonbibguard.json`. Returns the config plus an optional problem
/// description; on a fatal problem the returned config is the default one.
pub fn parse_config(text : String) -> (Config, String?) {
  let json = @json.parse(strip_bom(text)) catch {
    _ =>
      return (
        default_config(),
        Some("配置文件不是合法 JSON，已忽略"),
      )
  }
  let obj = match json {
    @json.Json::Object(m) => m
    _ =>
      return (
        default_config(),
        Some("配置文件的顶层必须是 JSON 对象，已忽略"),
      )
  }
  let mut format = ""
  let mut bib = ""
  let mut strict = false
  match json_string_field(obj, "bib") {
    Some(v) => bib = v
    None => ()
  }
  match json_string_field(obj, "format") {
    Some(v) => format = v
    None => ()
  }
  match json_bool_field(obj, "strict") {
    Some(v) => strict = v
    None => ()
  }
  let rules : Map[String, String] = Map([])
  let ignore : Array[String] = []
  let mut problem : String? = None
  match obj.get("ignore") {
    Some(@json.Json::Array(items)) =>
      for item in items {
        match item {
          @json.Json::String(s) =>
            if s == "" {
              problem = Some("ignore 里有空字符串，已跳过")
            } else {
              ignore.push(normalize_pattern(s))
            }
          _ =>
            problem = Some(
              "ignore 里的每一项都必须是字符串路径模式",
            )
        }
      }
    Some(_) =>
      problem = Some("ignore 必须是数组，例如 [\"docs/legacy/**\"]")
    None => ()
  }
  match obj.get("rules") {
    Some(@json.Json::Object(table)) =>
      table.each(fn(key, value) {
        match value {
          @json.Json::String(level) => {
            let lower = lowercase(level)
            if lower == "off" ||
              lower == "error" ||
              lower == "warning" ||
              lower == "info" {
              rules.set(key, lower)
            } else {
              problem = Some(
                "规则 \{key} 的级别 \{level} 无法识别，可用 off/error/warning/info",
              )
            }
          }
          _ =>
            problem = Some(
              "规则 \{key} 的级别必须是字符串（off/error/warning/info）",
            )
        }
      })
    Some(_) =>
      problem = Some("rules 必须是对象，例如 {\"MBG003\": \"off\"}")
    None => ()
  }
  ({ rules, format, strict, bib, ignore, }, problem)
}

///|
fn severity_from_tag(tag : String) -> Severity? {
  match tag {
    "error" => Some(Error)
    "warning" => Some(Warning)
    "info" => Some(Info)
    _ => None
  }
}

///|
/// Applies rule overrides to a report: drops `off` rules and rewrites severity
/// for the rest, then recomputes the counters so JSON/SARIF stay consistent.
pub fn apply_config(report : Report, config : Config) -> Report {
  let diags : Array[Diagnostic] = []
  let mut errors = 0
  let mut warnings = 0
  let mut infos = 0
  for d in report.diagnostics {
    let mut level = d.severity
    let mut keep = true
    if matches_ignore(d.file, config.ignore) {
      keep = false
    }
    match config.rules.get(d.code) {
      Some("off") => keep = false
      Some(tag) =>
        match severity_from_tag(tag) {
          Some(sev) => level = sev
          None => ()
        }
      _ => ()
    }
    if keep {
      diags.push({
        code: d.code,
        severity: level,
        file: d.file,
        line: d.line,
        column: d.column,
        message: d.message,
        suggestion: d.suggestion,
      })
      match level {
        Error => errors = errors + 1
        Warning => warnings = warnings + 1
        Info => infos = infos + 1
      }
    }
  }
  {
    diagnostics: diags,
    error_count: errors,
    warning_count: warnings,
    info_count: infos,
    citation_count: report.citation_count,
    entry_count: report.entry_count,
  }
}
