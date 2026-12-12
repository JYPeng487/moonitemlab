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
fn command(args : ArrayView[String]) -> Json raise {
  match args {
    ["score", spec, data] =>
      Json(@lab.parse_design(read_file(spec)).score_csv(read_file(data)))
    ["analyze", spec, data] =>
      Json(@lab.analyze(read_file(spec), read_file(data)))
    ["compare", spec, data, reference] => {
      let report = @lab.analyze(read_file(spec), read_file(data))
      Json(report.compare(reference))
    }
    _ =>
      fail(
        "usage: (score|analyze) DESIGN.json RESPONSES.csv | compare DESIGN.json RESPONSES.csv REFERENCE_FORM",
      )
  }
}

///|
fn main {
  println(command(@env.args()[2:]).stringify()) catch {
    error => {
      let diagnostic : Json = { "error": Json(error.to_string()) }
      println(diagnostic.stringify())
      set_failure()
    }
  }
}
