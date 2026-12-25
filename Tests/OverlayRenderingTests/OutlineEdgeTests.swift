// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Metal
import OverlayModel
import TestSupport
import Testing

@testable import OverlayRendering

/// `OutlineEdgeTests` guards how free shapes look, down to single pixels.
@Suite struct OutlineEdgeTests {
  /// `differences(between:and:)` compares a picture with an exact one.
  ///
  /// - Parameters:
  ///   - picture: `DrawnPicture`. A picture by the drawing engine.
  ///   - exact: `ExactPicture`. The same picture by Core Graphics.
  /// - Returns: `(largest: Double, average: Double)`. How different single pixels are. Those that
  ///   are equal are left out of the average.
  private func differences(
    between picture: DrawnPicture, and exact: ExactPicture
  ) -> (largest: Double, average: Double) {
    let differences = zip(picture.pixels, exact.coverage).map { abs(Double($0.w) - $1) }
    let changed = differences.filter { $0 > 0 }
    return (differences.max() ?? 0, changed.reduce(0, +) / Double(max(changed.count, 1)))
  }

  /// `freeShapesAreExact(turn:scale:limit:)` fails if a curve is cut into cells in the wrong way,
  /// if a hole or a part that overlaps another one is filled wrong, or if anything is placed or
  /// turned wrong.
  ///
  /// Every shape is drawn on a layer of its own, so a layer that is too small is noticed as well.
  /// If shapes are turned, their pixels are measured along the shape instead of along the picture,
  /// which gives slightly different edges. Overlapping parts are merged for Core Graphics, because
  /// it counts a pixel twice where two edges cross.
  ///
  /// - Parameters:
  ///   - turn: `Double`. The angle of all shapes in radians.
  ///   - scale: `Double`. How large they are.
  ///   - limit: `Double`. How much of a single pixel may be wrong.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(
    arguments: [
      (0, 1, 0.02), (0, 0.23, 0.02), (0, 1.9, 0.02), (0.7, 1, 0.09), (-2.6, 1.4, 0.09),
    ] as [(Double, Double, Double)])
  func freeShapesAreExact(turn: Double, scale: Double, limit: Double) async throws {
    let (columns, rows, cell) = (4, 3, 80)
    let size = try #require(PictureSize(width: columns * cell, height: rows * cell))
    let unit = 1080 / Double(size.height)
    let everything = DisplayShape.rectangle(center: .zero, size: [1e6, 1e6], cornerRadius: 0)
    var random = SeededGenerator(seed: 11)
    func point(_ range: Double) -> CGPoint {
      CGPoint(
        x: .random(in: -range...range, using: &random),
        y: .random(in: -range...range, using: &random))
    }
    var list = DisplayList()
    var shapes: [(path: CGPath, transform: CGAffineTransform)] = []
    for number in 0..<columns * rows {
      let path = CGMutablePath()
      path.move(to: point(18))
      for _ in 0..<3 { path.addCurve(to: point(18), control1: point(20), control2: point(20)) }
      path.addQuadCurve(to: point(18), control: point(20))
      path.addLine(to: point(18))
      path.closeSubpath()
      let (shift, start) = (point(0.5), point(7))
      let place = SIMD2(
        (Double(number % columns) + 0.5) * Double(cell) + shift.x,
        (Double(number / columns) + 0.5) * Double(cell) + shift.y)
      let content = DisplayList([.outline(Outline(path), at: [start.x, start.y], .white)])
      let transform = DisplayTransform(offset: place * unit, turn: turn, scale: scale * unit)
      list.add(.group(DisplayGroup(content, transform: transform, clip: everything)))
      let turned = CGAffineTransform(translationX: place.x, y: place.y).rotated(by: turn)
      let moved = turned.scaledBy(x: scale, y: scale).translatedBy(x: start.x, y: start.y)
      shapes.append((path.normalized(using: .winding), moved))
    }
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let picture = try await renderer.picture(of: list, size: size)
    let exact = try ExactPicture(width: size.width, height: size.height) { context in
      for (path, transform) in shapes {
        context.saveGState()
        context.concatenate(transform)
        context.addPath(path)
        context.fillPath()
        context.restoreGState()
      }
    }
    let (largest, average) = differences(between: picture, and: exact)
    #expect(largest < limit)
    #expect(average < limit / 10)
  }

  /// `longAreasAreExact()` fails if the area below a long chart has gaps or stripes, or if a hole
  /// in it is filled.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func longAreasAreExact() async throws {
    var random = SeededGenerator(seed: 3)
    var chart: [SIMD2<Double>] = [[10.3, 170.2]]
    for number in 0...3_000 {
      let height = chart[number].y + .random(in: -1.5...1.5, using: &random)
      chart.append([10.3 + Double(number) / 10, number == 0 ? 60 : min(max(height, 20), 90)])
    }
    chart.append([310.3, 170.2])
    let hole: [SIMD2<Double>] = [[100.5, 100.5], [140.5, 160], [250.2, 120.7]]
    let content = DisplayList([.outline(Outline(corners: [chart, hole]), at: .zero, .white)])
    let group = DisplayGroup(content, transform: DisplayTransform(scale: 6))
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(PictureSize(width: 320, height: 180))
    let picture = try await renderer.picture(of: DisplayList([.group(group)]), size: size)
    let exact = try ExactPicture(width: size.width, height: size.height) { context in
      for part in [chart, hole] {
        context.addLines(between: part.map { CGPoint(x: $0.x, y: $0.y) })
        context.closePath()
      }
      context.fillPath()
    }
    let (largest, average) = differences(between: picture, and: exact)
    #expect(largest < 0.03)
    #expect(average < 0.002)
  }

  /// `cellsAreUsedAgain()` fails if a letter is cut again in every frame, if a large letter is
  /// drawn with the coarse cells of a small one, or if two letters are exchanged.
  ///
  /// - Throws: `any Error`. If there is no graphics processor.
  @Test func cellsAreUsedAgain() throws {
    var store = OutlineStore(on: try #require(MTLCreateSystemDefaultDevice()))
    let shapes = [9.0, 5].map { Outline(corners: [[[0, 0], [$0, 0], [0, 9]]]) }
    func cells(_ outline: Outline, _ scale: Double) throws -> ObjectIdentifier {
      let grid = OutlineGrid(around: outline, scale: scale)
      let used = UsedOutline(element: 0, outline: outline, grid: grid)
      return ObjectIdentifier(try store.cells(of: used))
    }
    let first = try cells(shapes[0], 1)
    #expect(try cells(shapes[0], 1.99) == first)
    #expect(try cells(shapes[0], 2) != first)
    #expect(try cells(shapes[1], 1) != first)
    #expect(try cells(shapes[0], 1.5) == first)
  }

  /// `pixelsLookAtFewPieces()` fails if a letter gets slow to draw because its cells hold too much
  /// or things that cover nothing, or if a shape that is much larger than the picture fills the
  /// memory.
  @Test func pixelsLookAtFewPieces() {
    for letter in Typesetter().line("8gØ&", style: TextStyle(size: 100)).letters {
      let cut = OutlineCells(letter.outline, in: OutlineGrid(around: letter.outline, scale: 1.5))
      #expect(cut.pieces.count < 3 * cut.cells.count)
      #expect(cut.pieces.allSatisfy { $0.start.y != $0.end.y })
      #expect(cut.cells.count < 300)
    }
    let area = Outline(corners: [[[0, 0], [1e6, 0], [0, 1e6]]])
    #expect(OutlineCells(area, in: OutlineGrid(around: area, scale: 1)).cells.count < 300_000)
  }

  /// `everySizeIsPossible(scale:isSeen:)` fails if a shape that is extremely small or large leaves
  /// pixels that hold no color, or if one that is only very large disappears.
  ///
  /// - Parameters:
  ///   - scale: `Double`. How much a square is enlarged.
  ///   - isSeen: `Bool?`. If it covers the whole picture, or `nil` if that does not matter.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(
    arguments: [
      (1e-300, false), (1e-9, false), (1e3, true), (1e6, true), (1e12, nil), (1e38, nil),
      (1e300, nil),
    ] as [(Double, Bool?)])
  func everySizeIsPossible(scale: Double, isSeen: Bool?) async throws {
    let square = Outline(corners: [[[-9, -7], [8, -7], [8, 5], [-9, 5]]])
    let transform = DisplayTransform(offset: [500, 500], turn: 0.3, scale: scale)
    let group = DisplayGroup(
      DisplayList([.outline(square, at: .zero, .white)]), transform: transform)
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(PictureSize(width: 192, height: 108))
    let picture = try await renderer.picture(of: DisplayList([.group(group)]), size: size)
    #expect(picture.pixels.allSatisfy { (0...1).contains($0.w) })
    if let isSeen { #expect(picture.pixels.allSatisfy { ($0.w > 0.999) == isSeen }) }
  }
}
