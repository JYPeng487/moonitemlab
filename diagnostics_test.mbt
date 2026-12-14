///|
test "a suspect key changes item-rest direction while facility stays fixed" {
  let spec =
    #|{"items":[{"id":"q","type":"single","choices":["A","B","C"],"keys":["A"]},{"id":"rest","type":"score","max":3}]}
  let csv = "id,q,rest\n1,A,0\n2,A,1\n3,A,1\n4,B,2\n5,B,2\n6,B,3"
  let report = @moonitemlab.analyze(spec, csv)
  let q = report.forms[0].overall.items[0]
  assert_eq(q.facility, 0.5)
  assert_true((q.corrected_r.unwrap() + 0.8703882797784892).abs() < 1.0e-12)
  assert_eq(q.alpha_without, None)
  assert_true(q.options[1].flags.contains("positive_distractor_correlation"))
  assert_eq(q.options[2].selected, 0)
  assert_eq(q.options[2].selected_rest_mean, None)
  let changed = spec.replace(old="\"keys\":[\"A\"]", new="\"keys\":[\"B\"]")
  let updated = @moonitemlab.analyze(changed, csv).forms[0].overall.items[0]
  assert_eq(updated.facility, 0.5)
  assert_true(
    (updated.corrected_r.unwrap() - 0.8703882797784892).abs() < 1.0e-12,
  )
}

///|
test "equal rest means give no key or distractor warnings in either row order" {
  let spec =
    #|{"items":[{"id":"q","type":"single","choices":["A","B"],"keys":["A"]},{"id":"rest","type":"score","max":4}]}
  for
    rows in [
      "1,A,1\n2,A,3\n3,B,0\n4,B,1\n5,B,3\n6,B,4", "6,B,4\n5,B,3\n4,B,1\n3,B,0\n2,A,3\n1,A,1",
      "1,A,0.3\n2,B,0.2\n3,A,0\n4,B,0.1",
    ] {
    let report = @moonitemlab.analyze(spec, "id,q,rest\n" + rows)
    let q = report.forms[0].overall.items[0]
    assert_eq(q.corrected_r, Some(0.0))
    assert_false(q.flags.contains("negative_item_rest"))
    for option in q.options {
      assert_eq(option.selection_rest_r, Some(0.0))
      assert_true(option.flags.is_empty())
    }
    assert_false(report.review().contains("negative_item_rest"))
  }
}

///|
test "comparison follows the requested baseline, not input or column order" {
  let spec =
    #|{"items":[{"id":"q","type":"single","choices":["A","B"],"keys_by_form":{"X":["A"],"Y":["B"]}},{"id":"s","type":"binary"}]}
  let report = @moonitemlab.analyze(
    spec, "id,form,s,q\n1,Y,0,A\n2,Y,1,A\n1,X,1,A\n2,X,0,B",
  )
  let contrast = report.compare("X")[0]
  assert_eq(contrast.comparison, "Y")
  assert_eq(contrast.items[0].facility_delta, -0.5)
  assert_eq(contrast.items[0].corrected_r_delta, None)
  assert_eq(report.compare("Y")[0].total_mean_delta, 0.5)
  assert_true(report.forms[0].overall.items[0].options[1].keyed)
}

///|
test "incorrect design and invalid observed data fail before analysis" {
  let design =
    #|{"items":[{"id":"q","type":"binary"}]}
  for cell in ["", "-1", "2", "0.5", "NaN", "1e400"] {
    let rejected = try {
      ignore(@moonitemlab.analyze(design, "id,q\ns," + cell))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
  for
    text in [
      (
        #|{"items":[{"id":"q","type":"scale","min":1,"max":5,"reversed":true}]}
      ),
      (
        #|{"missing":"zero","items":[{"id":"q","type":"scale","min":1,"max":5}]}
      ),
      (
        #|{"items":[{"id":"q","type":"single","choices":["A","B"],"keys":["C"]}]}
      ),
      (
        #|{"items":[{"id":"q","type":"partial","choices":["A","B"],"keys":["A","B"]}]}
      ),
      (
        #|{"items":[{"id":"q","type":"binary"},{"id":"q","type":"binary"}]}
      ),
    ] {
    let rejected = try {
      ignore(@moonitemlab.parse_design(text))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "small item-rest differences survive a large omitted item" {
  let design =
    #|{"items":[{"id":"big","type":"score","max":1000000000},{"id":"tiny","type":"score","max":1}]}
  let report = @moonitemlab.analyze(
    design, "id,big,tiny\nx,999999998,0.000000001\ny,999999999,0.000000002\nz,1000000000,0.000000003",
  )
  let item = report.forms[0].overall.items[0]
  assert_true((item.corrected_r.unwrap() - 1.0).abs() < 1.0e-12)
}
