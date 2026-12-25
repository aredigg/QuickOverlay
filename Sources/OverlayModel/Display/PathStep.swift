// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics

/// `PathStep` is one instruction of a path.
///
/// ## Purpose
///
/// Core Graphics hands out the places of a path as unprotected memory. It is read here and nowhere
/// else.
enum PathStep {
  /// `move(to:)` begins a new part.
  ///
  /// - Parameter to: `CGPoint`. Where it begins.
  case move(to: CGPoint)

  /// `line(to:)` is a straight line from the last place.
  ///
  /// - Parameter to: `CGPoint`. Where it ends.
  case line(to: CGPoint)

  /// `curve(control:to:)` is a curve with one control point.
  ///
  /// - Parameters:
  ///   - control: `CGPoint`. Where it bends towards.
  ///   - to: `CGPoint`. Where it ends.
  case curve(control: CGPoint, to: CGPoint)

  /// `doubleCurve(first:second:to:)` is a curve with two control points.
  ///
  /// - Parameters:
  ///   - first: `CGPoint`. Where it bends towards in the beginning.
  ///   - second: `CGPoint`. Where it bends towards at the end.
  ///   - to: `CGPoint`. Where it ends.
  case doubleCurve(first: CGPoint, second: CGPoint, to: CGPoint)

  /// `close` returns to the beginning of the part.
  case close

  /// `isFinite` tells if all places are known.
  ///
  /// `Bool`. `false` if one of them is missing or endless.
  var isFinite: Bool {
    let places: [CGPoint] =
      switch self {
      case .move(let place), .line(let place): [place]
      case .curve(let control, let end): [control, end]
      case .doubleCurve(let first, let second, let end): [first, second, end]
      case .close: []
      }
    return places.allSatisfy { $0.x.isFinite && $0.y.isFinite }
  }

  /// `steps(of:)` reads a path.
  ///
  /// - Parameter path: `CGPath`. Any path.
  /// - Returns: `[PathStep]`. All of its instructions in order.
  static func steps(of path: CGPath) -> [PathStep] {
    var steps: [PathStep] = []
    unsafe path.applyWithBlock { element in
      let points = unsafe element.pointee.points
      switch unsafe element.pointee.type {
      case .moveToPoint: unsafe steps.append(.move(to: points[0]))
      case .addLineToPoint: unsafe steps.append(.line(to: points[0]))
      case .addQuadCurveToPoint: unsafe steps.append(.curve(control: points[0], to: points[1]))
      case .addCurveToPoint:
        unsafe steps.append(.doubleCurve(first: points[0], second: points[1], to: points[2]))
      case .closeSubpath: steps.append(.close)
      @unknown default: break
      }
    }
    return steps
  }
}
