// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import OverlayRendering
import TestSupport
import Testing

/// `ShapeEdgeTests` guards how every simple shape looks, down to single pixels.
@Suite struct ShapeEdgeTests {
  /// `Sample` is a kind of shape as it is used in gauges.
  ///
  /// ## Purpose
  ///
  /// Every formula has cases that are easy to get wrong, such as lines thinner than a pixel or two
  /// ends that nearly touch. Each has a name here, so a failed test tells which one it is.
  enum Sample: CaseIterable {
    /// `panel` is a rectangle with sharp corners.
    case panel

    /// `roundPanel` is a rectangle with round corners.
    case roundPanel

    /// `circle` is a filled circle.
    case circle

    /// `dot` is a circle that is hardly larger than a pixel.
    case dot

    /// `mark` is a short line with flat ends, as on a scale.
    case mark

    /// `hairline` is a line that is thinner than a pixel.
    case hairline

    /// `roundLine` is a line with round ends.
    case roundLine

    /// `arc` is a part of a ring with flat ends.
    case arc

    /// `roundArc` is a part of a ring with round ends.
    case roundArc

    /// `wholeRing` is a closed ring.
    case wholeRing

    /// `narrowArc` is a part of a ring whose ends nearly touch.
    case narrowArc

    /// `narrowGap` is a ring that is nearly closed.
    case narrowGap

    /// `pie` is a part of a ring that reaches the middle.
    case pie

    /// `needle` is a needle with a round tip.
    case needle

    /// `sharpNeedle` is a needle with a sharp tip.
    case sharpNeedle

    /// `shape(using:)` creates a shape of this kind with random numbers.
    ///
    /// - Parameter random: `inout SeededGenerator`. Decides the numbers.
    /// - Returns: `DisplayShape`. About 30 pixels large, around the zero point.
    func shape(using random: inout SeededGenerator) -> DisplayShape {
      func number(_ range: ClosedRange<Double>) -> Double { .random(in: range, using: &random) }
      let size = SIMD2(number(6...24), number(6...24))
      let end = SIMD2(number(4...12), number(-6...6))
      let (radius, start) = (number(7...12), number(-7...7))
      func ring(_ thickness: Double, _ sweep: Double, _ ends: DisplayShape.Ends) -> DisplayShape {
        .ring(
          center: .zero, radius: radius, thickness: thickness, start: start, sweep: sweep,
          ends: ends)
      }
      return switch self {
      case .panel: .rectangle(center: .zero, size: size, cornerRadius: 0)
      case .roundPanel:
        .rectangle(center: .zero, size: size, cornerRadius: number(0.1...1) * size.min() / 2)
      case .circle: .circle(center: .zero, radius: number(1.5...14))
      case .dot: .circle(center: .zero, radius: number(0.4...1.5))
      case .mark: .line(from: -end, to: end, thickness: number(1...5), ends: .flat)
      case .hairline:
        .line(
          from: -end, to: end, thickness: number(0.3...0.9), ends: size.x > 15 ? .flat : .round)
      case .roundLine: .line(from: -end, to: end, thickness: number(1.5...6), ends: .round)
      case .arc: ring(number(1...6), number(-6...6), .flat)
      case .roundArc: ring(number(1.5...6), number(-6...6), .round)
      case .wholeRing: ring(number(0.5...6), number(6.3...9), .round)
      case .narrowArc: ring(number(1...6), number(0.04...0.15), .flat)
      case .narrowGap: ring(number(1...6), number(6.13...6.24), .flat)
      case .pie:
        .ring(
          center: .zero, radius: radius / 2, thickness: radius + number(0...1), start: start,
          sweep: number(-6...6), ends: .flat)
      case .needle: .needle(from: -end, to: end, width: number(4...7), tip: number(1.5...4))
      case .sharpNeedle: .needle(from: -end, to: end, width: number(2...7), tip: 0)
      }
    }
  }

  /// `edgesAreSmooth(sample:)` fails if a shape is too large, too small, rough or blurred at its
  /// edges, or if it is turned, placed or cut off in the wrong way.
  ///
  /// Compares random shapes with an exact count. Every shape is drawn on a layer of its own, so a
  /// layer that is too small is noticed as well.
  ///
  /// - Parameter sample: `Sample`. The kind of shape.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: Sample.allCases)
  func edgesAreSmooth(sample: Sample) async throws {
    let (columns, rows, cell) = (5, 3, 40)
    let everything = DisplayShape.rectangle(center: .zero, size: [1e6, 1e6], cornerRadius: 0)
    let size = try #require(PictureSize(width: columns * cell, height: rows * cell))
    let unit = 1080 / Double(size.height)
    var random = SeededGenerator(seed: 5)
    var list = DisplayList()
    var shapes: [ExactShape] = []
    for number in 0..<columns * rows {
      let middle = SIMD2(Double(number % columns), Double(number / columns)) + 0.5
      let shift = SIMD2<Double>.random(in: -0.5...0.5, using: &random)
      let place = middle * Double(cell) + shift
      let turn = Double.random(in: -4...4, using: &random)
      let scale = Double.random(in: 0.9...1.1, using: &random)
      let shape = sample.shape(using: &random)
      let transform = DisplayTransform(offset: place * unit, turn: turn, scale: scale * unit)
      let pixels = DisplayTransform(offset: place, turn: turn, scale: scale)
      let content = DisplayList([.shape(shape, .white)])
      list.add(.group(DisplayGroup(content, transform: transform, clip: everything)))
      shapes.append(ExactShape(shape: shape, transform: pixels))
    }
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let picture = try await renderer.picture(of: list, size: size)
    var (largest, sum, count) = (0.0, 0.0, 0.0)
    var (drawn, wanted) = (0.0, 0.0)
    for y in 0..<size.height {
      for x in 0..<size.width {
        let exact = shapes[y / cell * columns + x / cell].coverage(x: x, y: y)
        let found = Double(picture.pixel(x: x, y: y).w)
        drawn += found
        wanted += exact
        guard found != exact else { continue }
        largest = max(largest, abs(found - exact))
        sum += abs(found - exact)
        count += 1
      }
    }
    #expect(largest < 0.12)
    #expect(sum / count < 0.021)
    #expect(abs(drawn / wanted - 1) < 0.007)
  }

  /// `shapesCanTurnIntoCircles()` fails if a line without length, an arc without an angle, a ring
  /// without a hole, or a needle that is shorter than it is wide does not look like a circle.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func shapesCanTurnIntoCircles() async throws {
    let (center, aside) = (SIMD2(605.0, 505), SIMD2(50.0, 20))
    let shapes: [DisplayShape] = [
      .circle(center: center, radius: 200),
      .line(from: center, to: center, thickness: 400, ends: .round),
      .ring(
        center: center + [0, 300], radius: 300, thickness: 400, start: 0, sweep: 0, ends: .round),
      .ring(
        center: center, radius: 98.75, thickness: 202.5, start: 1, sweep: 7, ends: .flat),
      .needle(from: center, to: center + aside, width: 400, tip: 40),
      .needle(from: center - aside, to: center, width: 40, tip: 400),
    ]
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(PictureSize(width: 192, height: 108))
    var pictures: [DrawnPicture] = []
    for shape in shapes {
      pictures.append(
        try await renderer.picture(of: DisplayList([.shape(shape, .white)]), size: size))
    }
    #expect(pictures[0].pixel(x: 60, y: 50).w == 1)
    for picture in pictures {
      let differences = zip(picture.pixels, pictures[0].pixels).map { abs($0.w - $1.w) }
      #expect(differences.allSatisfy { $0 < 0.005 })
    }
  }

  /// `hugeNumbersAreHarmless(number:)` fails if a shape that is much too large leaves pixels that
  /// hold no color at all.
  ///
  /// - Parameter number: `Double`. Far larger than any picture.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [1e6, 1e20, 1e38, 1e160, 1e300])
  func hugeNumbersAreHarmless(number: Double) async throws {
    let (near, far) = (SIMD2(90.0, 90), SIMD2(number, 90))
    let shapes: [DisplayShape] = [
      .circle(center: far, radius: number),
      .line(from: near, to: far, thickness: 20, ends: .round),
      .line(from: -far, to: far, thickness: number, ends: .flat),
      .ring(center: far, radius: number, thickness: 20, start: 0, sweep: 5, ends: .flat),
      .ring(center: near, radius: number, thickness: 20, start: 0, sweep: 5, ends: .round),
      .ring(center: near, radius: 50, thickness: number, start: 0, sweep: 5, ends: .round),
      .ring(center: near, radius: 50, thickness: number, start: 0, sweep: 5, ends: .flat),
      .ring(center: near, radius: 50, thickness: 20, start: number, sweep: -number, ends: .flat),
      .needle(from: near, to: far, width: 20, tip: 10),
      .needle(from: near, to: far, width: number, tip: 0),
      .needle(from: far, to: near, width: 20, tip: number),
    ]
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(PictureSize(width: 192, height: 108))
    for shape in shapes {
      let picture = try await renderer.picture(of: DisplayList([.shape(shape, .white)]), size: size)
      #expect(picture.pixels.allSatisfy { (0...1).contains($0.w) }, "\(shape)")
    }
  }
}
