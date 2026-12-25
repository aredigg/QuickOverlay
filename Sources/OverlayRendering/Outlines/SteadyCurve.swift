// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import simd

/// `SteadyCurve` is a curve that never turns back, neither sideways nor up and down.
///
/// ## Purpose
///
/// Any line along the picture meets such a curve once. Cutting it is therefore simple: every part
/// is what lies between two moments, if it is drawn in the time from 0 to 1.
struct SteadyCurve {
  /// `start` is where the curve begins.
  ///
  /// `SIMD2<Double>`. To the right and down, counted in cells.
  let start: SIMD2<Double>

  /// `control` is the point that the curve bends towards.
  ///
  /// `SIMD2<Double>`. To the right and down, counted in cells. Never outside of the rectangle
  /// between both ends.
  let control: SIMD2<Double>

  /// `end` is where the curve ends.
  ///
  /// `SIMD2<Double>`. To the right and down, counted in cells.
  let end: SIMD2<Double>

  /// `time(at:along:)` tells when the curve meets a line.
  ///
  /// - Parameters:
  ///   - line: `Double`. How far away the line is, counted in cells.
  ///   - axis: `Int`. 0 if that is to the right, 1 if it is down.
  /// - Returns: `Double`. From 0 to 1. One of both if the curve does not reach the line.
  func time(at line: Double, along axis: Int) -> Double {
    let sign = end[axis] < start[axis] ? -1.0 : 1.0
    let away = line - start[axis]
    if away * sign <= 0 { return 0 }
    if (line - end[axis]) * sign >= 0 { return 1 }
    let (before, after) = (control[axis] - start[axis], end[axis] - control[axis])
    let speed = (before * before + (after - before) * away).squareRoot()
    return away / (before + sign * speed)
  }

  /// `times(from:to:along:)` tells when the curve is between two lines.
  ///
  /// - Parameters:
  ///   - first: `Double`. How far away the first line is, counted in cells.
  ///   - last: `Double`. How far away the last line is.
  ///   - axis: `Int`. 0 if that is to the right, 1 if it is down.
  /// - Returns: `(from: Double, to: Double)`. Two times from 0 to 1. The second one is not smaller.
  func times(from first: Double, to last: Double, along axis: Int) -> (from: Double, to: Double) {
    let (one, other) = (time(at: first, along: axis), time(at: last, along: axis))
    return one < other ? (one, other) : (other, one)
  }

  /// `part(from:to:)` cuts out a part.
  ///
  /// - Parameters:
  ///   - from: `Double`. The time when it begins, from 0 to 1.
  ///   - to: `Double`. The time when it ends.
  /// - Returns: `SteadyCurve`. The part. It has the same ends as the whole curve at 0 and at 1.
  func part(from: Double, to: Double) -> SteadyCurve {
    SteadyCurve(start: blend(from, from), control: blend(from, to), end: blend(to, to))
  }

  /// `blend(_:_:)` finds a point that describes a part.
  ///
  /// - Parameters:
  ///   - one: `Double`. A time from 0 to 1.
  ///   - other: `Double`. Another time. If both are the same, the point is on the curve. If not,
  ///     it is the one that the part between them bends towards.
  /// - Returns: `SIMD2<Double>`. The point, counted in cells.
  func blend(_ one: Double, _ other: Double) -> SIMD2<Double> {
    let (first, last) = ((1 - one) * (1 - other), one * other)
    return start * first + control * (1 - first - last) + end * last
  }
}
