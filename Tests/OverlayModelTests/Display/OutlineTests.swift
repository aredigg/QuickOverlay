// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import OverlayModel
import Testing
import simd

/// `OutlineTests` guards the curves that letters and free shapes are drawn from.
@Suite struct OutlineTests {
  /// `area(of:)` measures the surface inside an outline.
  ///
  /// - Parameter outline: `Outline`. What to measure.
  /// - Returns: `Double`. Parts that are counted twice add twice, and holes are subtracted.
  private func area(of outline: Outline) -> Double {
    let doubled = outline.curves.reduce(0.0) { sum, curve in
      let (a, b, c) = (curve.start, curve.control, curve.end)
      func cross(_ p: SIMD2<Double>, _ q: SIMD2<Double>) -> Double { p.x * q.y - p.y * q.x }
      return sum + (2 * cross(a, b) + 2 * cross(b, c) + cross(a, c)) / 3
    }
    return abs(doubled) / 2
  }

  /// `overlappingPartsCountOnce()` fails if places where two parts of a letter overlap are drawn
  /// darker than the rest.
  @Test func overlappingPartsCountOnce() {
    let path = CGMutablePath()
    path.addRect(CGRect(x: 0, y: 0, width: 10, height: 4))
    path.addRect(CGRect(x: 6, y: 1, width: 10, height: 2))
    #expect(abs(area(of: Outline(path)) - 52) < 1e-6)
  }

  /// `holesStayOpen()` fails if the inside of a letter such as O is filled.
  @Test func holesStayOpen() {
    let path = CGMutablePath()
    path.addRect(CGRect(x: 0, y: 0, width: 10, height: 10))
    path.addLines(between: [
      CGPoint(x: 2, y: 2), CGPoint(x: 2, y: 8), CGPoint(x: 8, y: 8), CGPoint(x: 8, y: 2),
    ])
    path.closeSubpath()
    #expect(abs(area(of: Outline(path)) - 64) < 1e-6)
  }

  /// `curvesStayInPlace()` fails if round shapes get corners when their curves are simplified.
  @Test func curvesStayInPlace() {
    let (start, first, second, end) = (
      SIMD2<Double>(0, 0), SIMD2<Double>(0, 160), SIMD2<Double>(130, 300), SIMD2<Double>(300, 300)
    )
    let path = CGMutablePath()
    path.move(to: .zero)
    path.addCurve(
      to: CGPoint(x: 300, y: 300), control1: CGPoint(x: 0, y: 160),
      control2: CGPoint(x: 130, y: 300)
    )
    let original = (0...20_000).map { step in
      let t = Double(step) / 20_000
      let (a, b, c) = (mix(start, first, t: t), mix(first, second, t: t), mix(second, end, t: t))
      return mix(mix(a, b, t: t), mix(b, c, t: t), t: t)
    }
    let curves = Outline(path).curves.filter {
      simd_distance($0.control, ($0.start + $0.end) / 2) > 1e-6
    }
    #expect((4...40).contains(curves.count))
    for curve in curves {
      for t in [0, 0.2, 0.5, 0.8, 1] {
        let place = mix(
          mix(curve.start, curve.control, t: t), mix(curve.control, curve.end, t: t), t: t)
        let distance = original.map { simd_distance($0, place) }.min() ?? .infinity
        #expect(distance < 0.012)
      }
    }
  }

  /// `everyPartIsClosed()` fails if a shape that was left open leaks out to the side, or if
  /// pieces without length are kept and cost time for nothing.
  @Test func everyPartIsClosed() {
    let path = CGMutablePath()
    path.addLines(between: [CGPoint(x: 0, y: 0), CGPoint(x: 8, y: 0), CGPoint(x: 0, y: 6)])
    path.move(to: CGPoint(x: 28, y: 0))
    path.addQuadCurve(to: CGPoint(x: 20, y: 0), control: CGPoint(x: 24, y: 9))
    var change = SIMD2<Double>.zero
    let outline = Outline(path)
    for curve in outline.curves { change += curve.end - curve.start }
    #expect(simd_length(change) < 1e-9)
    #expect(outline.curves.allSatisfy { $0.start != $0.end })
    #expect(abs(area(of: outline) - (24 + 24)) < 1e-6)
  }

  /// `piecesNeverTurnBack()` fails if a line across a piece can meet it twice, or if the shape
  /// changes when pieces are divided.
  @Test func piecesNeverTurnBack() {
    let path = CGMutablePath()
    path.move(to: .zero)
    path.addQuadCurve(to: CGPoint(x: 3, y: 1), control: CGPoint(x: 10, y: -7))
    path.addQuadCurve(to: CGPoint(x: 1, y: 9), control: CGPoint(x: -8, y: 6))
    path.addCurve(
      to: .zero, control1: CGPoint(x: 9, y: 20), control2: CGPoint(x: -20, y: -9))
    let outline = Outline(path)
    for curve in outline.curves {
      let (before, after) = (curve.control - curve.start, curve.end - curve.control)
      #expect((before * after).min() >= 0)
    }
    let points = (0..<200).flatMap { x in
      (0..<200).map { CGPoint(x: Double(x) / 10 - 10.03, y: Double($0) / 10 - 5.07) }
    }
    let inside = points.count { path.normalized(using: .winding).contains($0) }
    #expect(abs(area(of: outline) - Double(inside) / 100) < 0.5)
  }

  /// `sizeIsKnown()` fails if a letter is placed or cut off by a rectangle that is too large or too
  /// small.
  @Test func sizeIsKnown() {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 1, y: 2))
    path.addQuadCurve(to: CGPoint(x: 9, y: 2), control: CGPoint(x: 5, y: -4))
    path.addLine(to: CGPoint(x: 4, y: 7))
    let outline = Outline(path)
    #expect(simd_distance(outline.topLeft, [1, -1]) < 1e-9)
    #expect(simd_distance(outline.bottomRight, [9, 7]) < 1e-9)
  }

  /// `areasComeFromCorners()` fails if an area is not closed, or if a hole in it is filled.
  @Test func areasComeFromCorners() {
    let hole: [SIMD2<Double>] = [[2, 2], [2, 4], [4, 4], [4, 2]]
    let outline = Outline(corners: [[[0, 0], [10, 0], [10, 5], [0, 5]], hole, [], [[20, 1]]])
    #expect(abs(area(of: outline) - 46) < 1e-6)
    #expect(simd_distance(outline.bottomRight, [10, 5]) < 1e-9)
  }

  /// `shapesWithoutSurfaceAreEmpty()` fails if something is prepared that nobody can see, such as
  /// the area below a chart that is still zero.
  @Test func shapesWithoutSurfaceAreEmpty() {
    for corners in [[], [[3, 3]], [[0, 5], [9, 5], [4, 5]]] as [[SIMD2<Double>]] {
      let outline = Outline(corners: [corners])
      #expect(outline.curves.isEmpty)
      #expect(outline.topLeft == .zero && outline.bottomRight == .zero)
    }
  }

  /// `impossiblePlacesGiveNothing(place:)` fails if a missing value in a chart stops the app, or
  /// if a part of the chart is shown as if it were all of it.
  ///
  /// - Parameter place: `CGPoint`. A place that nothing can be drawn at.
  @Test(arguments: [
    CGPoint(x: 8, y: Double.nan), CGPoint(x: Double.nan, y: 1), CGPoint(x: Double.infinity, y: 1),
  ])
  func impossiblePlacesGiveNothing(place: CGPoint) {
    let paths = [CGMutablePath(), CGMutablePath()]
    for path in paths {
      path.addRect(CGRect(x: 0, y: 0, width: 4, height: 4))
      path.move(to: CGPoint(x: 20, y: 20))
    }
    let end = CGPoint(x: 28, y: 20)
    paths[0].addQuadCurve(to: end, control: place)
    paths[1].addCurve(to: end, control1: CGPoint(x: 22, y: 9), control2: place)
    let part = SIMD2<Double>(place.x, place.y)
    let outlines =
      paths.map(Outline.init(_:)) + [
        Outline(corners: [[[0, 0], [4, 0], [4, 4]], [[8, 8], part, [9, 9]]])
      ]
    #expect(outlines.allSatisfy { $0.curves.isEmpty })
  }
}
