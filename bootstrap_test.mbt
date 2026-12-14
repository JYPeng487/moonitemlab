///|
test "four exhaustive draws reproduce type 7 quantiles and paired differences" {
  let spec =
    #|{"items":[{"id":"q","type":"single","choices":["A","B"],"keys":["A"]}]}
  let rev = spec.replace(old="\"keys\":[\"A\"]", new="\"keys\":[\"B\"]")
  let draws = [[0, 0], [0, 1], [1, 0], [1, 1]]
  let bands = @moonitemlab.bootstrap(
    spec,
    "id,q\n1,B\n2,A",
    indices=draws,
    revision=rev,
  )
  assert_eq(bands.draws, 4)
  assert_eq(bands.seed, None)
  assert_true((bands.mean.low.unwrap() - 0.0375).abs() < 1.0e-12)
  assert_true((bands.facility["q"].high.unwrap() - 0.9625).abs() < 1.0e-12)
  assert_true((bands.mean_delta.unwrap().low.unwrap() + 0.925).abs() < 1.0e-12)
  assert_eq(bands.alpha.status, "undefined_estimate")
}

///|
test "a resample with constant total is withheld without dropping other measures" {
  let spec =
    #|{"items":[{"id":"x","type":"binary"},{"id":"y","type":"binary"}]}
  let csv = "id,x,y\n1,0,0\n2,1,1"
  let bands = @moonitemlab.bootstrap(spec, csv, indices=[
    [0, 0],
    [0, 1],
    [1, 0],
    [1, 1],
  ])
  assert_eq(bands.alpha.status, "insufficient_valid_draws")
  assert_eq(bands.alpha.valid, 2)
  assert_eq(bands.alpha.high, None)
  assert_eq(bands.mean.valid, 4)
  let constant = @moonitemlab.bootstrap(spec, "id,x,y\n1,0,1\n2,1,0", draws=20)
  assert_eq(constant.mean.status, "degenerate")
  assert_eq(constant.alpha.valid, 0)
  let rejected = try {
    ignore(@moonitemlab.bootstrap(spec, csv, indices=[[0, 2]]))
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}

///|
test "a replayed draw agrees with its individually scored rows" {
  let spec =
    #|{"items":[{"id":"q","type":"single","choices":["A","B"],"keys":["A"]},{"id":"r","type":"binary"}]}
  let revised = spec.replace(old="\"keys\":[\"A\"]", new="\"keys\":[\"B\"]")
  let csv = "id,q,r\nx,B,0\ny,A,0\nz,A,1"
  // Manually enumerated totals, dichotomous facilities and paired mean changes.
  let indices = [[0, 1, 2], [0, 2, 2], [2, 2, 2], [1, 0, 0]]
  let means = [1.0, 4.0 / 3.0, 2.0, 1.0 / 3.0]
  let diffs = [-1.0 / 3.0, -1.0 / 3.0, -1.0, 1.0 / 3.0]
  let facilities = [2.0 / 3.0, 2.0 / 3.0, 1.0, 1.0 / 3.0]
  for i, sample in indices {
    let row = @moonitemlab.bootstrap(
      spec,
      csv,
      indices=[sample],
      revision=revised,
    )
    assert_true((row.mean.low.unwrap() - means[i]).abs() < 1.0e-12)
    assert_true(
      (row.mean_delta.unwrap().high.unwrap() - diffs[i]).abs() < 1.0e-12,
    )
    assert_true(
      (row.facility["q"].low.unwrap() - facilities[i]).abs() < 1.0e-12,
    )
  }
  let boundary = Array::make(10, [0, 1, 2])
  boundary[0] = [0, 0, 0]
  let band = @moonitemlab.bootstrap(spec, csv, indices=boundary)
  assert_eq(band.alpha.valid, 9)
  assert_true(band.alpha.low is Some(_))
  boundary[1] = [1, 1, 1]
  let below = @moonitemlab.bootstrap(spec, csv, indices=boundary)
  assert_eq(below.alpha.status, "insufficient_valid_draws")
}
