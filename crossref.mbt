// Crossref: BibTeX's entry-to-entry dependency mechanism.
//
// A `@inproceedings` entry may carry `crossref = {keyOfProceedings}` instead of
// repeating `booktitle`, `year`, `publisher` and so on. BibTeX resolves this at
// formatting time; MoonBibGuard resolves it at check time so that the
// missing-field and unused-entry rules judge the *effective* entry, not the
// literal one. The exact rules implemented here are normative and documented in
// `docs/spec.md` §4.

///|
/// A problem with the `crossref` or `xdata` link of one entry.
pub(all) enum CrossrefIssue {
  /// The referenced key does not exist in the library.
  Missing(String)
  /// The entry points at itself.
  SelfRef
  /// Following the chain comes back to a key already seen.
  Cycle(String)
  /// Parent type is not the one the child type expects.
  TypeMismatch(String, String, String)
  /// An `xdata` target does not exist.
  MissingXdata(String)
  /// An `xdata` target exists but is not an `@xdata` entry.
  XdataNotXdata(String, String)
  /// The `xdata` links form a loop.
  XdataCycle(String)
}

///|
/// First definition of `key`, or `None`. Duplicate keys are reported by MBG002;
/// inheritance always follows the first one so results stay deterministic.
pub fn first_entry(
  index : Map[String, Array[BibEntry]],
  key : String,
) -> BibEntry? {
  let found = index.get(key)
  match found {
    Some(list) => if list.length() > 0 { Some(list[0]) } else { None }
    None => None
  }
}

///|
/// The `crossref` target of an entry, if it declares one.
pub fn crossref_parent(entry : BibEntry) -> String? {
  entry.fields.get("crossref")
}

///|
/// Fields that must not be inherited from the parent entry.
fn non_inheritable(field : String) -> Bool {
  field == "crossref" ||
  field == "key" ||
  field == "entry_type" ||
  field == "xdata"
}

///|
/// Splits a comma/space separated key list (`xdata = {a, b}`).
fn split_keys(text : String) -> Array[String] {
  let cs = text.to_array()
  let out : Array[String] = []
  let n = cs.length()
  let mut i = 0
  while i < n {
    while i < n && (cs[i] == ',' || char_is_space(cs[i])) {
      i = i + 1
    }
    let start = i
    while i < n && cs[i] != ',' && !char_is_space(cs[i]) {
      i = i + 1
    }
    if i > start {
      out.push(slice_to_string(cs, start, i))
    }
  }
  out
}

///|
/// Keys listed in the `xdata` field (BibLaTeX's field-set reference), in
/// declaration order.
pub fn xdata_parents(entry : BibEntry) -> Array[String] {
  let raw = match entry.fields.get("xdata") {
    Some(v) => v
    None => return []
  }
  split_keys(raw)
}

///|
/// Parent entry types accepted for a child type, mirroring what the standard
/// BibTeX styles assume. An empty list means "any parent type is acceptable".
pub fn expected_parent_types(child_type : String) -> Array[String] {
  match child_type {
    "inproceedings" | "conference" => ["proceedings", "book"]
    "incollection" => ["book", "proceedings"]
    "article" => []
    _ => []
  }
}

///|
/// True when `child` crossref'ing `parent` is type-consistent.
fn type_consistent(child_type : String, parent_type : String) -> Bool {
  let allowed = expected_parent_types(child_type)
  if allowed.length() == 0 {
    return true
  }
  for t in allowed {
    if t == parent_type {
      return true
    }
  }
  false
}

///|
/// Resolves the fields an entry is *effectively* judged on: its own fields plus
/// everything inherited through `crossref`.
///
/// Rules (see `docs/spec.md` §4.2):
/// 1. A field defined on the child always wins.
/// 2. Every field of the parent except `crossref` is inherited when missing.
/// 3. `proceedings.title` additionally supplies `inproceedings.booktitle`,
///    which is how the standard styles fill `booktitle` for crossref'd papers.
/// 4. Chains are followed up to 16 levels; cycles are reported as MBG006 and
///    stop the walk instead of looping forever.
pub fn effective_fields(
  entry : BibEntry,
  index : Map[String, Array[BibEntry]],
  depth~ : Int32 = 0,
) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  entry.fields.each(fn(k, v) { out.set(k, v) })
  if depth >= 16 {
    return out
  }
  // `xdata` field sets are merged first: they are declared on the entry itself,
  // so they sit between "own fields" and the `crossref` parent.
  for key in xdata_parents(entry) {
    match first_entry(index, key) {
      Some(set) =>
        if set.entry_type == "xdata" {
          let inherited = effective_fields(set, index, depth=depth + 1)
          inherited.each(fn(k, v) {
            if !non_inheritable(k) {
              match out.get(k) {
                Some(_) => ()
                None => out.set(k, v)
              }
            }
          })
        }
      None => ()
    }
  }
  let parent_key = match crossref_parent(entry) {
    Some(k) => k
    None => return out
  }
  if parent_key == entry.key {
    return out
  }
  let parent = match first_entry(index, parent_key) {
    Some(p) => p
    None => return out
  }
  let inherited = effective_fields(parent, index, depth=depth + 1)
  inherited.each(fn(k, v) {
    if !non_inheritable(k) {
      match out.get(k) {
        Some(_) => ()
        None => out.set(k, v)
      }
    }
  })
  let is_paper = entry.entry_type == "inproceedings" ||
    entry.entry_type == "conference"
  if is_paper && parent.entry_type == "proceedings" {
    match out.get("booktitle") {
      Some(_) => ()
      None =>
        match inherited.get("title") {
          Some(t) => out.set("booktitle", t)
          None => ()
        }
    }
  }
  out
}

///|
/// True when walking the `xdata` links from `entry` comes back to `origin`.
fn xdata_loops(
  origin : String,
  entry : BibEntry,
  index : Map[String, Array[BibEntry]],
  depth : Int32,
) -> Bool {
  if depth >= 8 {
    return false
  }
  for key in xdata_parents(entry) {
    if key == origin {
      return true
    }
    match first_entry(index, key) {
      Some(next) =>
        if xdata_loops(origin, next, index, depth + 1) {
          return true
        }
      None => ()
    }
  }
  false
}

///|
/// The most severe problem with one entry's `crossref` / `xdata` links, or
/// `None`. `crossref` is checked first because it is core BibTeX; `xdata` is the
/// BibLaTeX extension and is checked second.
pub fn crossref_issue(
  entry : BibEntry,
  index : Map[String, Array[BibEntry]],
) -> CrossrefIssue? {
  let first = match crossref_parent(entry) {
    Some(k) => k
    None => ""
  }
  if first != "" {
    if first == entry.key {
      return Some(SelfRef)
    }
    let parent = match first_entry(index, first) {
      Some(p) => p
      None => return Some(Missing(first))
    }
    if !type_consistent(entry.entry_type, parent.entry_type) {
      return Some(TypeMismatch(first, entry.entry_type, parent.entry_type))
    }
    // Walk the chain: the parent may itself crossref another entry.
    let seen : Map[String, Bool] = Map([])
    seen.set(entry.key, true)
    let mut current = parent
    let mut steps = 0
    while steps < 16 {
      seen.set(current.key, true)
      let next = match crossref_parent(current) {
        Some(k) => k
        None => return xdata_issue(entry, index)
      }
      let revisited = match seen.get(next) {
        Some(_) => true
        None => false
      }
      if revisited {
        return Some(Cycle(next))
      }
      match first_entry(index, next) {
        Some(p) => current = p
        None => return Some(Missing(next))
      }
      steps = steps + 1
    }
    None
  } else {
    xdata_issue(entry, index)
  }
}

///|
/// `xdata` link problems: missing target, non-`@xdata` target, or a loop.
pub fn xdata_issue(
  entry : BibEntry,
  index : Map[String, Array[BibEntry]],
) -> CrossrefIssue? {
  let keys = xdata_parents(entry)
  if keys.length() == 0 {
    return None
  }
  for key in keys {
    match first_entry(index, key) {
      None => return Some(MissingXdata(key))
      Some(set) =>
        if set.entry_type != "xdata" {
          return Some(XdataNotXdata(key, set.entry_type))
        }
    }
  }
  if xdata_loops(entry.key, entry, index, 0) {
    return Some(XdataCycle(entry.key))
  }
  None
}
