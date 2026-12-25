// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import CoreGraphics
import simd

/// `Outline` is the edge of a letter or of any other shape.
///
/// ## Purpose
///
/// Letters and free shapes are drawn from their edges by the same code, sharp at every size and
/// angle. Apple's paths cannot be shared between threads, so they are turned into this first.
///
/// An outline never changes, and it is an object, not a value. The drawing engine can therefore
/// recognize it at once and reuse what it has prepared.
public final class Outline: Sendable, Hashable {
  /// `Curve` is one piece of an outline.
  ///
  /// ## Purpose
  ///
  /// One kind of curve is enough for everything, which keeps the work for each pixel small. Most
  /// letters are made of the same kind. A piece never turns back: it goes only to the left or only
  /// to the right, and only up or only down. A line across it therefore meets it once.
  public struct Curve: Sendable, Equatable {
    /// `start` is where the piece begins.
    ///
    /// `SIMD2<Double>`. To the right and down.
    public let start: SIMD2<Double>

    /// `control` is the point that the piece bends towards.
    ///
    /// `SIMD2<Double>`. In the middle between both ends if the piece is straight.
    public let control: SIMD2<Double>

    /// `end` is where the piece ends.
    ///
    /// `SIMD2<Double>`. The next piece of the same edge begins there.
    public let end: SIMD2<Double>
  }

  /// `curves` holds the edge.
  ///
  /// `[Curve]`. One or more closed parts. A part inside another one goes the other way round if it
  /// is a hole. Parts never overlap, because places that count twice would get too dark. Empty if
  /// there is nothing to draw.
  public let curves: [Curve]

  /// `topLeft` is the upper left corner of the smallest rectangle around the outline.
  ///
  /// `SIMD2<Double>`. Zero if there is nothing to draw.
  public let topLeft: SIMD2<Double>

  /// `bottomRight` is the lower right corner of the smallest rectangle around the outline.
  ///
  /// `SIMD2<Double>`. Zero if there is nothing to draw.
  public let bottomRight: SIMD2<Double>

  /// `init(_:)` creates an outline from a path.
  ///
  /// - Parameter path: `CGPath`. The shape. Parts that are open are closed with a straight line. If
  ///   a place is missing, the outline is empty.
  public convenience init(_ path: CGPath) {
    self.init(following: PathStep.steps(of: path))
  }

  /// `init(corners:)` creates an outline whose edges are straight, such as the area below a chart.
  ///
  /// - Parameter corners: `[[SIMD2<Double>]]`. The corners of each closed part, in order. A part
  ///   inside another one is a hole if its corners go the other way round. If a place is missing,
  ///   the outline is empty.
  public convenience init(corners: [[SIMD2<Double>]]) {
    self.init(
      following: corners.flatMap { part in
        part.enumerated().map { number, corner in
          let place = CGPoint(x: corner.x, y: corner.y)
          return number == 0 ? PathStep.move(to: place) : .line(to: place)
        }
      })
  }

  /// `init(following:)` creates an outline from instructions.
  ///
  /// Merges parts that overlap, and removes those without surface. This takes about 0.1 ms for a
  /// letter, and 0.3 ms for an area with a thousand corners.
  ///
  /// - Parameter steps: `[PathStep]`. How to draw the shape.
  private init(following steps: [PathStep]) {
    var pen = OutlinePen()
    if steps.allSatisfy(\.isFinite) {
      for step in PathStep.steps(of: Self.closed(steps).normalized(using: .winding)) {
        pen.follow(step)
      }
    }
    curves = pen.curves
    let first = curves.first?.start ?? .zero
    topLeft = curves.reduce(first) { pointwiseMin($0, $1.start) }
    bottomRight = curves.reduce(first) { pointwiseMax($0, $1.start) }
  }

  /// `==(_:_:)` compares two outlines.
  ///
  /// - Parameters:
  ///   - one: `Outline`. An outline.
  ///   - other: `Outline`. Another outline.
  /// - Returns: `Bool`. `true` if they look the same, also if they are different objects.
  public static func == (one: Outline, other: Outline) -> Bool {
    one === other || one.curves == other.curves
  }

  /// `hash(into:)` makes it possible to find an outline quickly.
  ///
  /// Only reads the size and the number of curves, because reading all of them takes too long.
  ///
  /// - Parameter hasher: `inout Hasher`. Collects the numbers.
  public func hash(into hasher: inout Hasher) {
    hasher.combine(topLeft)
    hasher.combine(bottomRight)
    hasher.combine(curves.count)
  }

  /// `path(at:)` turns the outline into a path again.
  ///
  /// - Parameter place: `SIMD2<Double>`. Where its zero point goes.
  /// - Returns: `CGPath`. The same shape, for the methods of Core Graphics.
  func path(at place: SIMD2<Double>) -> CGPath {
    let path = CGMutablePath()
    for curve in curves {
      let (start, control, end) = (
        curve.start + place, curve.control + place, curve.end + place
      )
      let next = CGPoint(x: start.x, y: start.y)
      if path.isEmpty || path.currentPoint != next { path.move(to: next) }
      path.addQuadCurve(
        to: CGPoint(x: end.x, y: end.y), control: CGPoint(x: control.x, y: control.y))
    }
    return path
  }

  /// `closed(_:)` draws a line back to the beginning of every part.
  ///
  /// Apple's method for merging parts returns wrong shapes if these lines are missing, even when
  /// the path says that the part is closed.
  ///
  /// - Parameter steps: `[PathStep]`. A path.
  /// - Returns: `CGPath`. The same shape with all lines.
  private static func closed(_ steps: [PathStep]) -> CGPath {
    let path = CGMutablePath()
    var start: CGPoint?
    func close() {
      guard let start else { return }
      if path.currentPoint != start { path.addLine(to: start) }
      path.closeSubpath()
    }
    for step in steps {
      switch step {
      case .move(let place):
        close()
        path.move(to: place)
        start = place
      case .line(let end): path.addLine(to: end)
      case .curve(let control, let end): path.addQuadCurve(to: end, control: control)
      case .doubleCurve(let first, let second, let end):
        path.addCurve(to: end, control1: first, control2: second)
      case .close: close()
      }
    }
    close()
    return path
  }
}
