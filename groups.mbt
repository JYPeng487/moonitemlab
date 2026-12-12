///|
/// Lower and upper groups ranked by scores on all *other* items. Cutoffs
/// include all ties. If the tails overlap, no group contrast is reported.
pub struct TailGroups {
  lower_cutoff : Double
  upper_cutoff : Double
  lower_count : Int32
  upper_count : Int32
  lower_facility : Double
  upper_facility : Double
  discrimination : Double
} derive(ToJson)

///|
fn tail_groups(
  item : Item,
  scores : Array[Double],
  rest : Array[Double],
) -> TailGroups? {
  let order = rest.copy()
  order.sort()
  let n = order.length()
  let size = n / 100 * 27 + (n % 100 * 27 + 99) / 100
  let low = order[size - 1]
  let high = order[n - size]
  guard !tied(low, high) else { return None }
  let lower = []
  let upper = []
  let range = item.maximum - item.minimum
  for i, value in rest {
    let fraction = (scores[i] - item.minimum) / range
    if value <= low || tied(value, low) {
      lower.push(fraction)
    } else if value >= high || tied(value, high) {
      upper.push(fraction)
    }
  }
  let lower_facility = average(lower)
  let upper_facility = average(upper)
  Some({
    lower_cutoff: low,
    upper_cutoff: high,
    lower_count: lower.length(),
    upper_count: upper.length(),
    lower_facility,
    upper_facility,
    discrimination: upper_facility - lower_facility,
  })
}
