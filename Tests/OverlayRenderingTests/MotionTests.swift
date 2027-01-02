// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import OverlayRendering
import TestSupport
import Testing
import simd

/// `MotionTests` guards that everything moves smoothly, by a small part of a pixel at a time.
@Suite(.usesFonts) struct MotionTests {
  /// `shapesMoveEvenly(sample:)` fails if a shape flickers while it moves slowly, or if it waits
  /// and then jumps to the next pixel.
  ///
  /// Parts of a ring that are hardly larger than a pixel are left out. They are approximated, and
  /// so faint that nobody can see them flicker.
  ///
  /// - Parameter sample: `ShapeEdgeTests.Sample`. The kind of shape.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: ShapeEdgeTests.Sample.allCases.filter { $0 != .narrowArc })
  func shapesMoveEvenly(sample: ShapeEdgeTests.Sample) async throws {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    var random = SeededGenerator(seed: 8)
    for _ in 0..<8 {
      let shape = sample.shape(using: &random)
      let turn = Double.random(in: -4...4, using: &random)
      let changes = try await changes(of: .shape(shape, .white), turn: turn, using: renderer)
      #expect(changes.light < 0.04, "\(shape)")
      #expect(changes.distance < 0.25, "\(shape)")
    }
  }

  /// `diagonalLinesMoveEvenly(thickness:limit:)` fails if a slanted line flickers.
  ///
  /// This is the hardest angle. All pixels along such a line lie in the same way to it, so what is
  /// wrong with one of them is not made good by the next.
  ///
  /// - Parameters:
  ///   - thickness: `Double`. In pixels.
  ///   - limit: `Double`. How much its light may change, as a part of it.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [(0.3, 0.03), (1.25, 0.005)])
  func diagonalLinesMoveEvenly(thickness: Double, limit: Double) async throws {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let line = DisplayShape.line(from: [-12, 0], to: [12, 0], thickness: thickness, ends: .flat)
    let changes = try await changes(of: .shape(line, .white), turn: .pi / 4, using: renderer)
    #expect(changes.light < limit)
  }

  /// `textMovesEvenly(size:)` fails if letters flicker, or if their places are rounded to pixels or
  /// to large parts of them.
  ///
  /// - Parameter size: `Double`. The size of the font in pixels.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [10.0, 14])
  func textMovesEvenly(size: Double) async throws {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let line = Typesetter().line("48,7", style: TextStyle(size: size))
    let text = DisplayElement.text(line, at: [-size, 0], .white)
    let changes = try await changes(of: text, turn: 0, using: renderer)
    #expect(changes.light < 0.001)
    #expect(changes.distance < 0.05)
  }

  /// `emojiMoveEvenly(size:turn:)` fails if a picture flickers, or if it jumps from pixel to pixel.
  ///
  /// - Parameters:
  ///   - size: `Double`. The size of the emoji in pixels.
  ///   - turn: `Double`. Its angle in radians.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [(9.0, 0.0), (24, 0), (24, 0.6)])
  func emojiMoveEvenly(size: Double, turn: Double) async throws {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let line = Typesetter().line("🚴", style: TextStyle(size: 100))
    let emoji = try #require(line.pictures.first)
    let picture = DisplayElement.picture(
      emoji.image, center: .zero, size: SIMD2(repeating: size))
    let changes = try await changes(of: picture, turn: turn, using: renderer)
    #expect(changes.light < 0.01)
    #expect(changes.distance < 0.05)
  }

  /// `changes(of:turn:using:)` moves an element in 48 small steps and compares the pictures.
  ///
  /// All steps are drawn next to each other in one picture. A real movement changes neither the
  /// light of an element nor where the middle of its light is inside of it.
  ///
  /// - Parameters:
  ///   - element: `DisplayElement`. Up to 30 pixels large, around the zero point.
  ///   - turn: `Double`. The angle of the element in radians.
  ///   - renderer: `FrameRenderer`. What draws.
  /// - Returns: `(light: Double, distance: Double)`. How much the light of a step differs from the
  ///   average at most, as a part of it, and how many pixels its middle is away from where it
  ///   should be.
  /// - Throws: `any Error`. If this Mac cannot draw.
  private func changes(
    of element: DisplayElement, turn: Double, using renderer: FrameRenderer
  ) async throws -> (light: Double, distance: Double) {
    let (columns, rows, cell) = (8, 6, 48)
    let size = try #require(PictureSize(width: columns * cell, height: rows * cell))
    let unit = 1080 / Double(size.height)
    let steps = (0..<columns * rows).map { number in
      let middle = SIMD2(Double(number % columns), Double(number / columns)) + 0.5
      return middle * Double(cell) + Double(number) * SIMD2(0.13, 0.059)
    }
    let groups = steps.map { step in
      DisplayElement.group(
        DisplayGroup(
          DisplayList([element]),
          transform: DisplayTransform(offset: step * unit, turn: turn, scale: unit)))
    }
    let picture = try await renderer.picture(of: DisplayList(groups), size: size)
    var lights = [Double](repeating: 0, count: steps.count)
    var places = [SIMD2<Double>](repeating: .zero, count: steps.count)
    for y in 0..<size.height {
      for x in 0..<size.width {
        let number = y / cell * columns + x / cell
        let light = Double(picture.pixel(x: x, y: y).w)
        lights[number] += light
        places[number] += light * (SIMD2(Double(x), Double(y)) + 0.5 - steps[number])
      }
    }
    let average = lights.reduce(0, +) / Double(steps.count)
    let middles = zip(places, lights).map { $0 / $1 }
    let middle = middles.reduce(.zero, +) / Double(steps.count)
    return (
      light: lights.map { abs($0 / average - 1) }.max() ?? 0,
      distance: middles.map { simd_distance($0, middle) }.max() ?? 0
    )
  }
}
