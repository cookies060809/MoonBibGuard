///|
fn count_of(report : @moonbibguard.Report, code : String) -> Int32 {
  let mut n = 0
  for d in report.diagnostics {
    if d.code == code {
      n = n + 1
    }
  }
  n
}

///|
/// A proceedings + one paper that only declares `crossref`, which is the shape
/// every real .bib uses to avoid repeating `booktitle`/`year`.
let crossref_bib = "@proceedings{conf2024, title = {Proc. of the Conf.}, year = {2024}, publisher = {ACM}}\n@inproceedings{lee2024, author = {Lee, K.}, title = {A Paper}, crossref = {conf2024}}"

///|
test "crossref inherits booktitle from the parent title" {
  let report = @moonbibguard.analyze("[@lee2024]", crossref_bib)
  // booktitle comes from the proceedings title, year/publisher are inherited,
  // so nothing is missing.
  assert_eq(count_of(report, "MBG004"), 0)
}

///|
test "crossref parent is not reported as unused when the child is cited" {
  let report = @moonbibguard.analyze("[@lee2024]", crossref_bib)
  assert_eq(count_of(report, "MBG003"), 0)
}

///|
test "crossref parent stays unused when nothing is cited" {
  let report = @moonbibguard.analyze("no citations here", crossref_bib)
  assert_eq(count_of(report, "MBG003"), 2)
}

///|
test "own field wins over inherited field" {
  let bib = "@proceedings{conf2024, title = {Parent Title}, year = {2024}}\n@inproceedings{lee2024, author = {Lee}, title = {Paper}, booktitle = {Own Booktitle}, crossref = {conf2024}}"
  let db = @moonbibguard.parse_bibtex(bib)
  let index : Map[String, Array[@moonbibguard.BibEntry]] = Map([])
  for e in db.entries {
    match index.get(e.key) {
      Some(list) => list.push(e)
      None => index.set(e.key, [e])
    }
  }
  let paper = db.entries[1]
  let fields = @moonbibguard.effective_fields(paper, index)
  assert_eq(fields.get("booktitle"), Some("Own Booktitle"))
  assert_eq(fields.get("year"), Some("2024"))
}

///|
test "missing crossref target is an error" {
  let bib = "@inproceedings{lee2024, author = {Lee}, title = {P}, crossref = {nope2024}}"
  let report = @moonbibguard.analyze("[@lee2024]", bib)
  assert_eq(count_of(report, "MBG006"), 1)
  assert_eq(report.error_count, 1)
}

///|
test "self crossref is reported instead of looping" {
  let bib = "@proceedings{self1, title = {T}, crossref = {self1}}"
  let report = @moonbibguard.analyze("[@self1]", bib)
  assert_eq(count_of(report, "MBG006"), 1)
}

///|
test "crossref cycle is reported" {
  let bib = "@misc{a1, title = {A}, crossref = {b1}}\n@misc{b1, title = {B}, crossref = {a1}}"
  let report = @moonbibguard.analyze("[@a1]", bib)
  assert_eq(count_of(report, "MBG006"), 2)
}

///|
test "type mismatch is a warning not an error" {
  let bib = "@article{art1, author = {A}, title = {T}, year = {2020}, journal = {J}}\n@inproceedings{lee2024, author = {L}, title = {P}, crossref = {art1}}"
  let report = @moonbibguard.analyze("[@lee2024]", bib)
  assert_eq(count_of(report, "MBG006"), 1)
  assert_eq(report.error_count, 0)
  assert_eq(report.warning_count >= 1, true)
}

///|
test "crossref chain inherits through two levels" {
  let bib = "@book{root, title = {Root Book}, publisher = {P}, year = {2020}}\n@proceedings{mid, title = {Mid Proc}, crossref = {root}}\n@inproceedings{leaf, author = {L}, title = {Leaf}, crossref = {mid}}"
  let report = @moonbibguard.analyze("[@leaf]", bib)
  // booktitle from mid.title, publisher/year through the chain.
  assert_eq(count_of(report, "MBG004"), 0)
  assert_eq(count_of(report, "MBG003"), 0)
}

///|
test "undefined macro is a syntax error instead of a silent literal" {
  let bib = "@article{a1, author = {A}, title = {T}, year = {2020}, journal = JMLR}"
  let report = @moonbibguard.analyze("[@a1]", bib)
  assert_eq(count_of(report, "MBG005"), 1)
  assert_eq(report.error_count, 1)
}

///|
test "numeric bare value is not treated as an undefined macro" {
  let bib = "@article{a1, author = {A}, title = {T}, year = 2020, journal = {J}}"
  let report = @moonbibguard.analyze("[@a1]", bib)
  assert_eq(count_of(report, "MBG005"), 0)
}

///|
test "macro defined before use expands" {
  let bib = "@string{jmlr = {Journal of Machine Learning Research}}\n@article{a1, author = {A}, title = {T}, year = {2020}, journal = jmlr}"
  let report = @moonbibguard.analyze("[@a1]", bib)
  assert_eq(count_of(report, "MBG005"), 0)
}
