///|
test "KR-20 matches raw alpha on binary items, including negative values" {
  let identical = @moonitemlab.consistency(
    [[1.0, 0.0], [1.0, 0.0]],
    binary=true,
  )
  assert_eq(identical.alpha, Some(1.0))
  assert_eq(identical.kr20, Some(1.0))
  let weak = @moonitemlab.consistency(
    [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0]],
    binary=true,
  )
  assert_true((weak.alpha.unwrap() + 2.0).abs() < 1.0e-10)
  assert_true((weak.kr20.unwrap() + 2.0).abs() < 1.0e-10)
}

///|
test "undefined reliability is explicit" {
  let constant = @moonitemlab.consistency([[0.0, 1.0], [1.0, 0.0]])
  assert_eq(constant.alpha, None)
  assert_eq(constant.alpha_reason, Some("constant_total"))
  assert_eq(constant.kr20_reason, Some("requires_binary_items"))
}

///|
test "equivalent fractional totals have no reliability denominator" {
  let result = @moonitemlab.consistency([[0.1, 0.3, 0.0], [0.2, 0.0, 0.3]])
  assert_eq(result.alpha_reason, Some("constant_total"))
  assert_eq(result.alpha, None)
  let near = @moonitemlab.consistency([[0.1, 0.3, 0.0], [0.2, 0.0, 0.30001]])
  assert_true(near.alpha is Some(_))
}
