///|
test "CSV keeps empty fields, UTF-8, escaped quotes and embedded line breaks" {
  let rows = @moonitemlab.parse_csv(
    "\uFEFFid,q1,q2\r\n\"张,三\",\"a\"\"b\",\r\n\"x\ny\",,z",
  )
  assert_eq(rows.length(), 3)
  assert_eq(rows[0][0], "id")
  assert_eq(rows[1][0], "张,三")
  assert_eq(rows[1][1], "a\"b")
  assert_eq(rows[1][2], "")
  assert_eq(rows[2][0], "x\ny")
  assert_eq(rows[2][1], "")
}

///|
test "CSV rejects ragged or incorrectly quoted inputs" {
  for input in ["", "a,b\n1", "\"a\"x", "a\"b", "\"bad"] {
    let rejected = try {
      ignore(@moonitemlab.parse_csv(input))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}
