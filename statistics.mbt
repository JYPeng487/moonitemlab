///|
/// Round-off in sums such as 0.1 + 0.2 must not create a new rank or a
/// nonzero variance relative to an equivalent total entered as 0.3.
fn tied(a : Double, b : Double) -> Bool {
  let scale = if a.abs() > b.abs() { a.abs() } else { b.abs() }
  (a - b).abs() <= 1.0e-14 * (1.0 + scale)
}

///|
fn normalize_constant_total(values : Array[Double]) -> Unit {
  let mut low = values[0]
  let mut high = low
  for v in values {
    if v < low {
      low = v
    }
    if v > high {
      high = v
    }
  }
  if low != high && tied(low, high) {
    let common = average(values)
    for i = 0; i < values.length(); i = i + 1 {
      values[i] = common
    }
  }
}

///|
/// Empirical distribution. Variance and SD use the sample denominator n-1.
pub struct Summary {
  count : Int32
  mean : Double
  minimum : Double
  maximum : Double
  variance : Double?
  sd : Double?
} derive(ToJson)

///|
fn average(values : Array[Double]) -> Double {
  let mut mean = 0.0
  for i, x in values {
    mean += (x - mean) / (i + 1).to_double()
  }
  mean
}

///|
fn centered_sum(values : Array[Double], mean : Double) -> Double {
  let mut total = 0.0
  for x in values {
    let diff = x - mean
    total += diff * diff
  }
  total
}

///|
fn describe(values : Array[Double]) -> Summary {
  let count = values.length()
  let mean = average(values)
  let mut minimum = values[0]
  let mut maximum = values[0]
  for x in values {
    if x < minimum {
      minimum = x
    }
    if x > maximum {
      maximum = x
    }
  }
  let variance = if count < 2 {
    None
  } else {
    Some(centered_sum(values, mean) / (count - 1).to_double())
  }
  { count, mean, minimum, maximum, variance, sd: variance.map(x => x.sqrt()), }
}

///|
/// Pearson correlation, including the point-biserial special case.
/// Constant columns are undefined, not zero discrimination.
fn correlation(x : Array[Double], y : Array[Double]) -> Double? {
  let xm = average(x)
  let ym = average(y)
  let mut xx = 0.0
  let mut yy = 0.0
  let mut xy = 0.0
  let mut correction = 0.0
  for i, a in x {
    let dx = a - xm
    let dy = y[i] - ym
    xx += dx * dx
    yy += dy * dy
    // Centered products of opposite signs often cancel. Compensate for
    // rounding so that the order of responses has less effect on the sign.
    let term = dx * dy - correction
    let next = xy + term
    correction = next - xy - term
    xy = next
  }
  guard xx > 0.0 && yy > 0.0 else { return None }
  let r = xy / (xx.sqrt() * yy.sqrt())
  // A residue at numerical zero must not trigger a directional review flag.
  if r.abs() <= 1.0e-14 {
    return Some(0.0)
  }
  Some(if r > 1.0 { 1.0 } else if r < -1.0 { -1.0 } else { r })
}

///|
pub struct Reliability {
  alpha : Double?
  kr20 : Double?
  alpha_reason : String?
  kr20_reason : String?
} derive(ToJson)

///|
/// Raw alpha uses centered sums of squares so that the common variance
/// denominator cancels. Negative values provide information and are retained.
fn coefficient(k : Int32, sum_item_ss : Double, total_ss : Double) -> Double? {
  guard k >= 2 && total_ss > 0.0 else { return None }
  Some(k.to_double() / (k - 1).to_double() * (1.0 - sum_item_ss / total_ss))
}

///|
fn reliability(
  columns : Array[Array[Double]],
  sums : Array[Double],
  binary : Bool,
) -> Reliability {
  let k = columns.length()
  let n = sums.length()
  let total_ss = centered_sum(sums, average(sums))
  let reason = if k < 2 {
    Some("fewer_than_two_items")
  } else if n < 2 {
    Some("fewer_than_two_records")
  } else if total_ss == 0.0 {
    Some("constant_total")
  } else {
    None
  }
  let mut sum_item_ss = 0.0
  let mut sum_pq = 0.0
  for values in columns {
    let m = average(values)
    sum_item_ss += centered_sum(values, m)
    if binary {
      sum_pq += m * (1.0 - m)
    }
  }
  let alpha = coefficient(k, sum_item_ss, total_ss)
  let kr20 = if binary {
    coefficient(k, sum_pq, total_ss / n.to_double())
  } else {
    None
  }
  {
    alpha,
    kr20,
    alpha_reason: reason,
    kr20_reason: if binary {
      reason
    } else {
      Some("requires_binary_items")
    },
  }
}

///|
/// Column-major score matrix. Each row must represent the same set of people.
/// Set binary to request KR-20 and require every score to be zero or one.
pub fn consistency(
  columns : Array[Array[Double]],
  binary~ : Bool = false,
) -> Reliability raise {
  guard !columns.is_empty() && !columns[0].is_empty() else {
    fail("empty score matrix")
  }
  let sums = Array::make(columns[0].length(), 0.0)
  for column in columns {
    guard column.length() == sums.length() else {
      fail("unequal score column lengths")
    }
    for i, value in column {
      guard value.abs() <= 1.0e9 else {
        fail("nonfinite or out-of-range score")
      }
      guard !binary || value == 0.0 || value == 1.0 else {
        fail("expected binary score")
      }
      sums[i] += value
    }
  }
  normalize_constant_total(sums)
  reliability(columns, sums, binary)
}
