///|
/// Host adapter only. Parsing, scoring and analysis all run in MoonBit.
extern "js" fn load_utf8(path : String) -> String =
  #| path => {
  #|   try {
  #|     const bytes = process.getBuiltinModule("fs").readFileSync(path);
  #|     return "+" + new TextDecoder("utf-8", {fatal: true}).decode(bytes);
  #|   } catch (error) { return "-" + error.message; }
  #| }

///|
extern "js" fn set_failure() -> Unit =
  #| () => { process.exitCode = 1; }

///|
fn read_file(path : String) -> String raise {
  let result = load_utf8(path)
  let body = result[1:].to_owned()
  guard result.has_prefix("+") else { fail(path + ": " + body) }
  body
}

///|
fn command(args : ArrayView[String]) -> String raise {
  match args {
    ["html", spec, data, opts] =>
      @lab.study(read_file(spec), read_file(data), read_file(opts)).html()
    ["html", spec, data, opts, revised] =>
      @lab.study(
        read_file(spec),
        read_file(data),
        read_file(opts),
        revision=read_file(revised),
      ).html()
    ["study", spec, data, opts] =>
      Json(@lab.study(read_file(spec), read_file(data), read_file(opts))).stringify()
    ["study", spec, data, opts, revised] =>
      Json(
        @lab.study(
          read_file(spec),
          read_file(data),
          read_file(opts),
          revision=read_file(revised),
        ),
      ).stringify()
    ["rescore", spec, revised, data] =>
      Json(@lab.rescore(read_file(spec), read_file(revised), read_file(data))).stringify()
    ["score", spec, data] =>
      Json(@lab.parse_design(read_file(spec)).score_csv(read_file(data))).stringify()
    ["analyze", spec, data] =>
      Json(@lab.analyze(read_file(spec), read_file(data))).stringify()
    ["review", spec, data] =>
      @lab.analyze(read_file(spec), read_file(data)).review()
    ["compare", spec, data, reference] => {
      let report = @lab.analyze(read_file(spec), read_file(data))
      Json(report.compare(reference)).stringify()
    }
    _ =>
      fail(
        "usage: (study|html) DESIGN CSV OPTIONS [REVISION] | rescore DESIGN.json REVISED.json RESPONSES.csv | (score|analyze|review) DESIGN.json RESPONSES.csv | compare DESIGN.json RESPONSES.csv REFERENCE_FORM",
      )
  }
}

///|
fn main {
  println(command(@env.args()[2:])) catch {
    error => {
      let diagnostic : Json = { "error": Json(error.to_string()) }
      println(diagnostic.stringify())
      set_failure()
    }
  }
}
