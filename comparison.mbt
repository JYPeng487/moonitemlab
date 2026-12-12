///|
/// Descriptive differences between matching columns of two forms. All deltas
/// are comparison minus reference; no assumption of equivalent cohorts.
pub struct ItemContrast {
  id : String
  reference_facility : Double
  comparison_facility : Double
  facility_delta : Double
  corrected_r_delta : Double?
} derive(ToJson)

///|
pub struct Contrast {
  reference : String
  comparison : String
  reference_count : Int32
  comparison_count : Int32
  total_mean_delta : Double
  items : Array[ItemContrast]
} derive(ToJson)

///|
/// Compare each other form with a named reference using the common design.
pub fn Report::compare(
  self : Report,
  reference : String,
) -> Array[Contrast] raise {
  guard self.forms.length() >= 2 else {
    fail("comparison needs at least two forms")
  }
  let matches = self.forms.filter(f => f.form == reference)
  guard matches.length() == 1 else {
    fail("unknown reference form " + reference)
  }
  let baseline = matches[0]
  let result = []
  for candidate in self.forms {
    if candidate.form == reference {
      continue
    }
    let items = []
    for i, b in candidate.overall.items {
      let a = baseline.overall.items[i]
      let delta = match (a.corrected_r, b.corrected_r) {
        (Some(x), Some(y)) => Some(y - x)
        _ => None
      }
      items.push({
        id: b.id,
        reference_facility: a.facility,
        comparison_facility: b.facility,
        facility_delta: b.facility - a.facility,
        corrected_r_delta: delta,
      })
    }
    result.push({
      reference,
      comparison: candidate.form,
      reference_count: baseline.retained,
      comparison_count: candidate.retained,
      total_mean_delta: candidate.overall.total.mean -
      baseline.overall.total.mean,
      items,
    })
  }
  result
}
