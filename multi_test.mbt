///|
fn diags_of(
  report : @moonbibguard.Report,
  code : String,
) -> Array[@moonbibguard.Diagnostic] {
  let out : Array[@moonbibguard.Diagnostic] = []
  for d in report.diagnostics {
    if d.code == code {
      out.push(d)
    }
  }
  out
}

///|
fn count_diags(report : @moonbibguard.Report, code : String) -> Int32 {
  diags_of(report, code).length()
}

///|
test "citation resolves across two libraries" {
  let libs = [
    (
      "a.bib", "@article{a1, author = {A}, title = {T}, year = {2020}, journal = {J}}",
    ),
    (
      "b.bib", "@article{b1, author = {B}, title = {U}, year = {2021}, journal = {K}}",
    ),
  ]
  let report = @moonbibguard.analyze_libraries(
    [("p.md", "[@a1] and [@b1]")],
    libs,
  )
  assert_eq(report.diagnostics.length(), 0)
  assert_eq(report.entry_count, 2)
}

///|
test "crossref works across library files" {
  let libs = [
    ("lib.bib", "@proceedings{conf2024, title = {Proc.}, year = {2024}}"),
    (
      "papers.bib", "@inproceedings{lee2024, author = {L}, title = {P}, crossref = {conf2024}}",
    ),
  ]
  let report = @moonbibguard.analyze_libraries([("p.md", "[@lee2024]")], libs)
  assert_eq(report.diagnostics.length(), 0)
}

///|
test "duplicate key across files names the origin file" {
  let libs = [
    ("a.bib", "@misc{dup, title = {A}}"),
    ("b.bib", "@misc{dup, title = {B}}"),
  ]
  let report = @moonbibguard.analyze_libraries([("p.md", "[@dup]")], libs)
  let diags = diags_of(report, "MBG002")
  assert_eq(diags.length(), 1)
  assert_eq(diags[0].file, "b.bib")
  // The message points back at the first definition.
  assert_eq(diags[0].message.contains("a.bib"), true)
}

///|
test "syntax error is attributed to its own file" {
  let libs = [
    ("good.bib", "@misc{ok, title = {T}}"),
    ("bad.bib", "@misc{broken, title = {T}"),
  ]
  let report = @moonbibguard.analyze_libraries([("p.md", "[@ok]")], libs)
  let diags = diags_of(report, "MBG005")
  assert_eq(diags.length() > 0, true)
  assert_eq(diags[0].file, "bad.bib")
}

///|
test "xdata supplies a required field" {
  let bib = "@xdata{pub, publisher = {Springer}}\n@book{b1, author = {A}, title = {T}, year = {2020}, xdata = {pub}}"
  let report = @moonbibguard.analyze("[@b1]", bib)
  assert_eq(count_diags(report, "MBG004"), 0)
  assert_eq(report.diagnostics.length(), 0)
}

///|
test "own field wins over xdata" {
  let bib = "@xdata{pub, publisher = {Springer}, address = {Berlin}}\n@book{b1, author = {A}, title = {T}, year = {2020}, publisher = {AW}, xdata = {pub}}"
  let db = @moonbibguard.parse_bibtex(bib)
  let index : Map[String, Array[@moonbibguard.BibEntry]] = Map([])
  for e in db.entries {
    match index.get(e.key) {
      Some(list) => list.push(e)
      None => index.set(e.key, [e])
    }
  }
  let book = db.entries[1]
  let fields = @moonbibguard.effective_fields(book, index)
  assert_eq(fields.get("publisher"), Some("AW"))
  assert_eq(fields.get("address"), Some("Berlin"))
}

///|
test "missing xdata target is an error" {
  let bib = "@book{b1, author = {A}, title = {T}, year = {2020}, publisher = {P}, xdata = {nope}}"
  let report = @moonbibguard.analyze("[@b1]", bib)
  assert_eq(count_diags(report, "MBG006"), 1)
  assert_eq(report.error_count, 1)
}

///|
test "xdata pointing at a normal entry is a warning" {
  let bib = "@misc{other, title = {O}}\n@book{b1, author = {A}, title = {T}, year = {2020}, publisher = {P}, xdata = {other}}"
  let report = @moonbibguard.analyze("[@b1]", bib)
  assert_eq(count_diags(report, "MBG006"), 1)
  assert_eq(report.error_count, 0)
}

///|
test "xdata cycle is reported" {
  let bib = "@xdata{s1, publisher = {P}, xdata = {s2}}\n@xdata{s2, address = {A}, xdata = {s1}}\n@book{b1, author = {A}, title = {T}, year = {2020}, xdata = {s1}}"
  let report = @moonbibguard.analyze("[@b1]", bib)
  assert_eq(count_diags(report, "MBG006") > 0, true)
}

///|
test "xdata entry has no required fields of its own" {
  let bib = "@xdata{only, publisher = {Springer}}\n@book{b1, author = {A}, title = {T}, year = {2020}, xdata = {only}}"
  let report = @moonbibguard.analyze("[@b1]", bib)
  for d in report.diagnostics {
    assert_eq(d.code == "MBG004" && d.message.contains("only"), false)
  }
}

///|
test "xdata set is used when the referencing entry is cited" {
  let bib = "@xdata{pub, publisher = {Springer}}\n@book{b1, author = {A}, title = {T}, year = {2020}, xdata = {pub}}"
  let report = @moonbibguard.analyze("[@b1]", bib)
  assert_eq(count_diags(report, "MBG003"), 0)
}
