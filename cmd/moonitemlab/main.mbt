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
  guard args is [mode, design_path, csv_path] &&
    (mode == "score" || mode == "analyze") else {
    fail("usage: moonitemlab (score|analyze) DESIGN.json RESPONSES.csv")
  }
  let spec = read_file(design_path)
  let csv = read_file(csv_path)
  if mode == "score" {
    Json(@lab.parse_design(spec).score_csv(csv))
  } else {
    Json(@lab.analyze(spec, csv))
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
