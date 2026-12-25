// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import simd

/// `OutlinePen` follows a path and turns it into curves of one kind.
///
/// ## Purpose
///
/// Paths can have lines and two kinds of curves. Curves with two control points take much more work
/// to draw, so they are replaced by several simpler ones that nobody can tell apart from them.
struct OutlinePen {
  /// `tolerance` is how far a simplified curve may be from the original.
  ///
  /// `Double`. In units of the outline. One unit is two pixels in 3840×2160, and nobody can see a
  /// hundredth of a pixel.
  private static let tolerance = 0.005

  /// `curves` holds the pieces so far.
  ///
  /// `[Outline.Curve]`. In the order of the path.
  private(set) var curves: [Outline.Curve] = []

  /// `start` is where the current part began.
  ///
  /// `SIMD2<Double>`. The part is closed there.
  private var start = SIMD2<Double>.zero

  /// `place` is where the pen is.
  ///
  /// `SIMD2<Double>`. The end of the last piece.
  private var place = SIMD2<Double>.zero

  /// `follow(_:)` carries out one instruction.
  ///
  /// - Parameter step: `PathStep`. The next instruction. All of its places must be known.
  mutating func follow(_ step: PathStep) {
    switch step {
    case .move(let next):
      place = SIMD2(next.x, next.y)
      start = place
    case .line(let next): line(to: SIMD2(next.x, next.y))
    case .curve(let control, let next):
      curve(to: SIMD2(next.x, next.y), control: SIMD2(control.x, control.y))
    case .doubleCurve(let first, let second, let next):
      curve(
        to: SIMD2(next.x, next.y), first: SIMD2(first.x, first.y), second: SIMD2(second.x, second.y)
      )
    case .close: line(to: start)
    }
  }

  /// `line(to:)` adds a straight piece.
  ///
  /// - Parameter next: `SIMD2<Double>`. Where it ends.
  private mutating func line(to next: SIMD2<Double>) {
    curve(to: next, control: (place + next) / 2)
  }

  /// `curve(to:control:)` adds a piece that is already of the right kind.
  ///
  /// A piece that turns back is divided where it turns.
  ///
  /// - Parameters:
  ///   - next: `SIMD2<Double>`. Where it ends. A piece without length is left out.
  ///   - control: `SIMD2<Double>`. Where it bends towards.
  private mutating func curve(to next: SIMD2<Double>, control: SIMD2<Double>) {
    guard next != place else { return }
    let (before, after) = (control - place, next - control)
    for axis in 0..<2 where before[axis] * after[axis] < 0 {
      let part = before[axis] / (before[axis] - after[axis])
      var (first, second) = (mix(place, control, t: part), mix(control, next, t: part))
      let middle = mix(first, second, t: part)
      first[axis] = middle[axis]
      second[axis] = middle[axis]
      curve(to: middle, control: first)
      curve(to: next, control: second)
      return
    }
    curves.append(Outline.Curve(start: place, control: control, end: next))
    place = next
  }

  /// `curve(to:first:second:)` replaces a curve with two control points by simpler ones.
  ///
  /// How many are needed follows from how far a single one would be off. That error becomes eight
  /// times smaller when the number doubles. Curves that Apple only wrote in the longer form come
  /// back as one exact piece.
  ///
  /// - Parameters:
  ///   - next: `SIMD2<Double>`. Where the curve ends.
  ///   - first: `SIMD2<Double>`. Where it bends towards in the beginning.
  ///   - second: `SIMD2<Double>`. Where it bends towards at the end.
  private mutating func curve(
    to next: SIMD2<Double>, first: SIMD2<Double>, second: SIMD2<Double>
  ) {
    let points = [place, first, second, next]
    let error = simd_length(next - place + 3 * (first - second)) * 3.0.squareRoot() / 36
    let count = min(max(cbrt(error / Self.tolerance).rounded(.up), 1), 100)
    for number in stride(from: 1, through: count, by: 1) {
      let (from, to) = ((number - 1) / count, number / count)
      let start = Self.blend(points, from, from, from)
      let first = Self.blend(points, from, from, to)
      let second = Self.blend(points, from, to, to)
      let end = number == count ? next : Self.blend(points, to, to, to)
      curve(to: end, control: (3 * (first + second) - start - end) / 4)
    }
  }

  /// `blend(_:_:_:_:)` finds a point that describes a part of a curve.
  ///
  /// Three equal fractions give a place on the curve. The beginning and the end of a part, mixed,
  /// give the control points of that part.
  ///
  /// - Parameters:
  ///   - points: `[SIMD2<Double>]`. The beginning, both control points and the end of the curve.
  ///   - r: `Double`. The first fraction, from 0 to 1.
  ///   - s: `Double`. The second fraction, from 0 to 1.
  ///   - t: `Double`. The third fraction, from 0 to 1.
  /// - Returns: `SIMD2<Double>`. The place or the control point.
  private static func blend(
    _ points: [SIMD2<Double>], _ r: Double, _ s: Double, _ t: Double
  ) -> SIMD2<Double> {
    let first = mix(points[0], points[1], t: r)
    let middle = mix(points[1], points[2], t: r)
    let last = mix(points[2], points[3], t: r)
    return mix(mix(first, middle, t: s), mix(middle, last, t: s), t: t)
  }
}
