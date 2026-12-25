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
public final class Outline: Sendable, Equatable {
  /// `Curve` is one piece of an outline.
  ///
  /// ## Purpose
  ///
  /// One kind of curve is enough for everything, which keeps the work for each pixel small. Most
  /// letters are made of the same kind.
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

  /// `init(_:)` creates an outline from a path.
  ///
  /// Merges parts that overlap, which takes about 0.1 ms for a letter.
  ///
  /// - Parameter path: `CGPath`. The shape. Parts that are open are closed with a straight line. If
  ///   a place is missing, the outline is empty.
  public init(_ path: CGPath) {
    let steps = PathStep.steps(of: path)
    guard steps.allSatisfy(\.isFinite) else {
      curves = []
      return
    }
    var pen = OutlinePen()
    for step in PathStep.steps(of: Self.closed(steps).normalized(using: .winding)) {
      pen.follow(step)
    }
    curves = pen.curves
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
