///|
/// Raw percentile endpoints. Missing endpoints are always explained by status.
pub struct Interval {
  valid : Int32
  status : String
  low : Double?
  high : Double?
} derive(ToJson)

///|
/// All quantities in a cohort use the same respondent indices on each draw.
pub struct Intervals {
  draws : Int32
  seed : Int32?
  mean : Interval
  mean_delta : Interval?
  facility : Map[String, Interval]
  alpha : Interval
  sections : Map[String, Interval]
} derive(ToJson)

///|
/// The reference implementation uses linear interpolation at (n - 1) p.
fn quantile7(sorted : Array[Double], p : Double) -> Double {
  let index = (sorted.length() - 1).to_double() * p
  let left = index.to_int()
  if left + 1 >= sorted.length() {
    sorted[left]
  } else {
    sorted[left] +
    (sorted[left + 1] - sorted[left]) * (index - left.to_double())
  }
}

///|
fn bounds(values : Array[Double], count : Int32, defined : Bool) -> Interval {
  let valid = values.length()
  if !defined {
    return { valid, status: "undefined_estimate", low: None, high: None, }
  }
  if valid * 10 < count * 9 {
    return { valid, status: "insufficient_valid_draws", low: None, high: None, }
  }
  values.sort()
  let status = if tied(values[0], values[valid - 1]) {
    "degenerate"
  } else {
    "ok"
  }
  {
    valid,
    status,
    low: Some(quantile7(values, 0.025)),
    high: Some(quantile7(values, 0.975)),
  }
}

///|
/// Park-Miller with Schrage's factorization, keeping intermediate products
/// within signed 32-bit range. Reject the incomplete tail before taking mod n.
priv struct Sampler {
  mut state : Int32
}

///|
fn Sampler::index(self : Sampler, n : Int32) -> Int32 {
  let ceiling = 2147483646 - 2147483646 % n
  while true {
    let next = 16807 * (self.state % 127773) - 2836 * (self.state / 127773)
    self.state = if next > 0 { next } else { next + 2147483647 }
    if self.state - 1 < ceiling {
      return (self.state - 1) % n
    }
  }
  abort("unreachable")
}

///|
/// Mean and centered sum of squares for one column, in one pass. Use
/// actual sampled minima and maxima to catch resamples with no variation.
fn sample_stats(
  values : Array[Double],
  indices : Array[Int32],
  total : Bool,
) -> (Double, Double) {
  let mut lo = values[indices[0]]
  let mut hi = lo
  let mut mean = 0.0
  let mut ss = 0.0
  for j, i in indices {
    let x = values[i]
    if x < lo {
      lo = x
    }
    if x > hi {
      hi = x
    }
    let d = x - mean
    mean += d / (j + 1).to_double()
    ss += d * (x - mean)
  }
  (mean, if total && tied(lo, hi) { 0.0 } else { ss })
}

///|
priv struct ScaleDraws {
  name : String
  positions : Array[Int32]
  totals : Array[Double]
  alphas : Array[Double]
  defined : Bool
}

///|
fn scale_draws(
  name : String,
  positions : Array[Int32],
  columns : Array[Array[Double]],
) -> ScaleDraws {
  let totals = Array::make(columns[0].length(), 0.0)
  for j in positions {
    for i, x in columns[j] {
      totals[i] += x
    }
  }
  normalize_constant_total(totals)
  let defined = positions.length() > 1 && !totals.all(x => x == totals[0])
  { name, positions, totals, alphas: [], defined, }
}

///|
fn draw_intervals(
  items : Array[Item],
  rows : Array[ScoredRow],
  changes : Array[PersonChange]?,
  count : Int32,
  seed : Int32,
  fixed : Array[Array[Int32]]?,
) -> Intervals raise {
  let n = rows.length()
  guard n > 0 && n <= 2147483646 else {
    fail("bootstrap needs a nonempty cohort")
  }
  guard count > 0 && count <= 100000 else { fail("draws must be in 1..100000") }
  guard seed >= 1 && seed <= 2147483646 else {
    fail("seed must be in 1..2147483646")
  }
  let rng = Sampler::{ state: seed, }
  let columns = Array::makei(items.length(), j => {
    rows.map(row => row.responses[j].points)
  })
  let parts : Map[String, Array[Int32]] = Map([])
  for j, item in items {
    if item.section != "" {
      if !parts.contains(item.section) {
        parts[item.section] = []
      }
      parts[item.section].push(j)
    }
  }
  let all = scale_draws("", Array::makei(items.length(), j => j), columns)
  let scales = [all]
  for name in parts.keys() {
    scales.push(scale_draws(name, parts[name], columns))
  }
  let facilities : Array[Array[Double]] = Array::makei(items.length(), _ => [])
  let ss = Array::make(items.length(), 0.0)
  let means = []
  let differences = []
  let sampled = Array::make(n, 0.0)
  let generated = Array::make(n, 0)
  for draw = 0; draw < count; draw = draw + 1 {
    let sample = match fixed {
      Some(preset) => {
        let a = preset[draw]
        guard a.length() == n && a.all(i => i >= 0 && i < n) else {
          fail("invalid resample indices")
        }
        a
      }
      None => {
        for i = 0; i < n; i = i + 1 {
          generated[i] = rng.index(n)
        }
        generated
      }
    }
    for j, item in items {
      let (mean, v) = sample_stats(columns[j], sample, false)
      facilities[j].push((mean - item.minimum) / (item.maximum - item.minimum))
      ss[j] = v
    }
    for scale in scales {
      let (mean, total_ss) = sample_stats(scale.totals, sample, true)
      if scale.name == "" {
        means.push(mean)
      }
      let mut sum = 0.0
      for j in scale.positions {
        sum += ss[j]
      }
      if coefficient(scale.positions.length(), sum, total_ss) is Some(a) {
        scale.alphas.push(a)
      }
    }
    if changes is Some(paired) {
      for j, i in sample {
        sampled[j] = paired[i].delta
      }
      differences.push(net_change(sampled) / n.to_double())
    }
  }
  let facility = Map([])
  for j, item in items {
    facility[item.id] = bounds(facilities[j], count, true)
  }
  let sections = Map([])
  for scale in scales {
    if scale.name != "" {
      sections[scale.name] = bounds(scale.alphas, count, scale.defined)
    }
  }
  {
    draws: count,
    seed: if fixed is None {
      Some(seed)
    } else {
      None
    },
    mean: bounds(means, count, true),
    facility,
    sections,
    alpha: bounds(all.alphas, count, all.defined),
    mean_delta: if changes is Some(_) {
      Some(bounds(differences, count, true))
    } else {
      None
    },
  }
}

///|
/// Bootstrap one form by row. Optional zero-based draws let an independent
/// program supply the exact resamples for deterministic verification.
pub fn bootstrap(
  design_json : String,
  csv : String,
  draws~ : Int32 = 1000,
  seed~ : Int32 = 1212,
  indices? : Array[Array[Int32]],
  revision? : String,
) -> Intervals raise {
  let design = parse_design(design_json)
  let table = design.score_csv(csv)
  guard table.forms.length() == 1 else { fail("use study for multiple forms") }
  let form = table.forms[0]
  let variant = design.for_form(form.name)
  let paired = match revision {
    None => None
    Some(spec) => {
      let b = aligned_revision(design, spec).for_form(form.name)
      let (positions, _) = key_updates(variant, b)
      Some(form.rows.map(r => score_changes(r, b, positions)))
    }
  }
  let count = match indices {
    Some(x) => x.length()
    None => draws
  }
  draw_intervals(variant.items, form.rows, paired, count, seed, indices)
}
