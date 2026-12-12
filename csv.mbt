///|
priv enum CsvState {
  Start
  Plain
  Quoted
  Closed
}

///|
/// Parse a comma-delimited table. Keep quoted newlines and trailing empty
/// fields. A terminal line break does not add an empty record.
pub fn parse_csv(text : String) -> Array[Array[String]] raise {
  let rows = []
  let mut row = []
  let field = StringBuilder()
  let mut state = Start
  let mut after_cr = false
  let mut first = true
  for ch in text {
    if first {
      first = false
      if ch == '\uFEFF' {
        continue
      }
    }
    if after_cr {
      after_cr = false
      if ch == '\n' {
        continue
      }
    }
    if state is Quoted {
      if ch == '"' {
        state = Closed
      } else {
        field.write_char(ch)
      }
      continue
    }
    if ch == ',' || ch == '\n' || ch == '\r' {
      row.push(field.to_string())
      field.reset()
      state = Start
      if ch != ',' {
        rows.push(row)
        row = []
        after_cr = ch == '\r'
      }
      continue
    }
    let record = rows.length() + 1
    if ch == '"' {
      match state {
        Start => state = Quoted
        Closed => {
          field.write_char('"')
          state = Quoted
        }
        _ => fail("unexpected quote in record \{record}")
      }
    } else {
      guard !(state is Closed) else {
        fail("unexpected text after closing quote in record \{record}")
      }
      field.write_char(ch)
      state = Plain
    }
  }
  guard !(state is Quoted) else { fail("unterminated quoted CSV field") }
  if !row.is_empty() || !(state is Start) {
    row.push(field.to_string())
    rows.push(row)
  }
  guard !rows.is_empty() else { fail("empty response table") }
  let width = rows[0].length()
  for i, values in rows {
    guard values.length() == width else {
      fail("record \{i + 1} has \{values.length()} columns, expected \{width}")
    }
  }
  rows
}
