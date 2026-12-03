// Crossref: BibTeX's entry-to-entry dependency mechanism.
//
// A `@inproceedings` entry may carry `crossref = {keyOfProceedings}` instead of
// repeating `booktitle`, `year`, `publisher` and so on. BibTeX resolves this at
// formatting time; MoonBibGuard resolves it at check time so that the
// missing-field and unused-entry rules judge the *effective* entry, not the
// literal one. The exact rules implemented here are normative and documented in
// `docs/spec.md` §4.

///|
/// A problem with the `crossref` link of one entry.
pub(all) enum CrossrefIssue {
  /// The referenced key does not exist in the library.
  Missing(String)
  /// The entry points at itself.
  SelfRef
  /// Following the chain comes back to a key already seen.
  Cycle(String)
  /// Parent type is not the one the child type expects.
  TypeMismatch(String, String, String)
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
  field == "crossref" || field == "key" || field == "entry_type"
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
/// The most severe problem with one entry's `crossref` link, or `None`.
/// Checked in the order that matters to a reader: the link is broken before it
/// is merely ill-typed.
pub fn crossref_issue(
  entry : BibEntry,
  index : Map[String, Array[BibEntry]],
) -> CrossrefIssue? {
  let first = match crossref_parent(entry) {
    Some(k) => k
    None => return None
  }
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
      None => return None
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
}
