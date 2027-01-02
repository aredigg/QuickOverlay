// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import Metal
import OverlayModel
import TestSupport
import Testing
import simd

@testable import OverlayRendering

/// `PictureElementTests` guards how pictures with their own colors look in the overlay.
@Suite(.usesFonts) struct PictureElementTests {
  /// `image(width:height:in:color:)` creates a picture from its colors.
  ///
  /// - Parameters:
  ///   - width: `Int`. In points of the picture.
  ///   - height: `Int`. In points of the picture.
  ///   - space: `CFString`. The name of the colors in Core Graphics.
  ///   - color: `(_ x: Int, _ y: Int) -> SIMD4<UInt8>`. Red, green, blue and opacity of a point,
  ///     from the top left. The colors are not multiplied by the opacity.
  /// - Returns: `CGImage`. The picture.
  /// - Throws: `any Error`. If Core Graphics cannot create it.
  private func image(
    width: Int, height: Int, in space: CFString = CGColorSpace.sRGB,
    color: (_ x: Int, _ y: Int) -> SIMD4<UInt8>
  ) throws -> CGImage {
    let colors = (0..<width * height).map { color($0 % width, $0 / width) }
    let bytes = colors.flatMap { [$0.x, $0.y, $0.z, $0.w] }
    let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
    let space = try #require(CGColorSpace(name: space))
    let format = CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)
    return try #require(
      unsafe CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: 4 * width, space: space, bitmapInfo: format, provider: provider, decode: nil,
        shouldInterpolate: true, intent: .defaultIntent))
  }

  /// `draw(_:width:)` draws elements and hands over the picture.
  ///
  /// - Parameters:
  ///   - elements: `[DisplayElement]`. What to draw. One pixel has ten units.
  ///   - width: `Int`. The width in pixels.
  /// - Returns: `DrawnPicture`. It is 108 pixels high.
  /// - Throws: `any Error`. If this Mac cannot draw.
  private func draw(_ elements: [DisplayElement], width: Int = 192) async throws -> DrawnPicture {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(PictureSize(width: width, height: 108))
    return try await renderer.picture(of: DisplayList(elements), size: size)
  }

  /// `colorsAreKept()` fails if a picture is mirrored or exchanged with another one, if its numbers
  /// are taken for amounts of light, or if its transparency changes its colors.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func colorsAreKept() async throws {
    var random = SeededGenerator(seed: 5)
    let spaces: [(name: CFString, space: DisplayColor.Space)] = [
      (CGColorSpace.sRGB, .sRGB), (CGColorSpace.displayP3, .displayP3),
    ]
    let (width, height) = (7, 5)
    let colors = spaces.map { _ in
      (0..<width * height).map { _ in
        SIMD4<UInt8>.random(in: 0...255, using: &random)
      }
    }
    let elements = try spaces.indices.map { number in
      let image = try image(width: width, height: height, in: spaces[number].name) { x, y in
        colors[number][y * width + x]
      }
      let place = SIMD2(Double(number * 20 + 3), 9) + SIMD2(Double(width), Double(height)) / 2
      return DisplayElement.picture(image, center: place * 10, size: [70, 50])
    }
    let picture = try await draw(elements)
    for (number, space) in spaces.enumerated() {
      let differences = colors[number].enumerated().map { place, color in
        let parts = SIMD4<Double>(color) / 255
        let meant = DisplayColor(
          red: parts.x, green: parts.y, blue: parts.z, opacity: parts.w, in: space.space)
        let found = picture.pixel(x: number * 20 + 3 + place % width, y: 9 + place / width)
        let expected = SIMD4(meant.light * meant.opacity, meant.opacity)
        return abs(SIMD4<Double>(found) - expected).max()
      }
      #expect((differences.max() ?? 1) < 0.002, "\(space.name)")
    }
    #expect(picture.pixels.count { $0.w > 0.001 } <= spaces.count * width * height)
  }

  /// `everyPointCounts(eighths:)` fails if a picture that is made smaller skips some of its points,
  /// so that thin lines in it flicker or disappear, or if its edges are not where they should be.
  ///
  /// Core Graphics draws the same picture eight times as large. Its points then begin and end
  /// exactly between two pixels, so the result is exact.
  ///
  /// - Parameter eighths: `SIMD2<Int>`. The width and the height of a point in eighths of a pixel.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [[8, 8], [5, 7], [3, 3], [2, 2]] as [SIMD2<Int>])
  func everyPointCounts(eighths: SIMD2<Int>) async throws {
    var random = SeededGenerator(seed: 6)
    let image = try image(width: 61, height: 42) { _, _ in
      SIMD4(.random(in: 0...255, using: &random), 0, 255, Bool.random(using: &random) ? 255 : 0)
    }
    let size = SIMD2(61.0, 42) * SIMD2<Double>(eighths) / 8
    let place = SIMD2(3.375, 2.625)
    let element = DisplayElement.picture(image, center: (place + size / 2) * 10, size: size * 10)
    let picture = try await draw([element])
    let exact = try ExactPicture(width: 192, height: 108, detail: 8) { context in
      context.interpolationQuality = .none
      context.translateBy(x: place.x, y: place.y + size.y)
      context.scaleBy(x: 1, y: -1)
      context.draw(image, in: CGRect(x: 0, y: 0, width: size.x, height: size.y))
    }
    let (largest, average) = exact.differences(from: picture)
    #expect(largest < 0.005)
    #expect(average < 0.001)
  }

  /// `smallCopiesAreExact()` fails if a picture that is shown much smaller than it is gets darker,
  /// if it is moved, or if patterns appear in it.
  ///
  /// Red grows from the left to the right, and green from the top to the bottom. Blue is a pattern
  /// in which one of 16 points is bright. It must look even.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func smallCopiesAreExact() async throws {
    let image = try image(width: 640, height: 320, in: CGColorSpace.linearSRGB) { x, y in
      [UInt8(x * 255 / 639), UInt8(y * 255 / 319), x % 4 == 1 && y % 4 == 2 ? 255 : 0, 255]
    }
    let picture = try await draw([.picture(image, center: [503, 306], size: [200, 100])])
    let differences = (0..<19 * 9).map { place in
      let (x, y) = (place % 19, place / 19)
      let light = SIMD4((Double(x) + 1.2) / 20, (Double(y) + 0.9) / 10, 1 / 16, 1)
      return abs(SIMD4<Double>(picture.pixel(x: 41 + x, y: 26 + y)) - light).max()
    }
    #expect((differences.max() ?? 1) < 0.004)
  }

  /// `largePicturesAreSmooth()` fails if single points of a picture can be seen when it is made
  /// larger, or if it gets darker or transparent at its edges.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func largePicturesAreSmooth() async throws {
    let gray = CGColorSpace.linearSRGB
    let steps = try image(width: 5, height: 2, in: gray) { x, _ in
      SIMD4(repeating: UInt8(51 * (x + 1))).replacing(
        with: 255, where: [false, false, false, true])
    }
    let picture = try await draw([.picture(steps, center: [800, 500], size: [1000, 400])])
    let differences = (0..<100 * 40).map { place in
      let light = min(max((Double(place % 100) + 0.5) / 20 + 0.5, 1), 5) / 5
      let found = SIMD4<Double>(picture.pixel(x: 30 + place % 100, y: 30 + place / 100))
      return abs(found - [light, light, light, 1]).max()
    }
    #expect((differences.max() ?? 1) < 0.002)
  }

  /// `picturesAreFaded()` fails if a picture ignores the group that it is in, or if an
  /// emoji ignores how transparent its text is.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func picturesAreFaded() async throws {
    let half = DisplayColor(red: 0, green: 0, blue: 0, opacity: 0.5)
    let line = Typesetter().line("🚴", style: TextStyle(size: 700))
    let emoji = try #require(line.pictures.first)
    let picture = DisplayElement.picture(emoji.image, center: emoji.center, size: emoji.size)
    func inside(_ element: DisplayElement, opacity: Double) -> DisplayElement {
      .group(
        DisplayGroup(
          DisplayList([element]), transform: DisplayTransform(offset: [400, 900], turn: -0.2),
          opacity: opacity))
    }
    let full = try await draw([inside(picture, opacity: 1)])
    #expect(full.pixels.count { $0.w > 0.99 } > 500)
    let faded = [
      inside(picture, opacity: 0.5), inside(.text(line, at: .zero, half), opacity: 1),
      inside(.text(line, at: .zero, .white), opacity: 0.5),
    ]
    for element in faded {
      let found = try await draw([element])
      let differences = zip(found.pixels, full.pixels).map { abs($0 - $1 / 2).max() }
      #expect((differences.max() ?? 1) < 0.001)
    }
  }

  /// `edgesAreThoseOfRectangles(size:)` fails if a picture that is turned or thinner than a pixel
  /// has other edges than a rectangle, which are known to be right.
  ///
  /// - Parameter size: `SIMD2<Double>`. The width and height of the picture in units.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [[600, 350], [700, 13], [4, 600], [7, 6]] as [SIMD2<Double>])
  func edgesAreThoseOfRectangles(size: SIMD2<Double>) async throws {
    let white = try image(width: 30, height: 20) { _, _ in SIMD4(repeating: 255) }
    let elements: [DisplayElement] = [
      .picture(white, center: [3, 4], size: size),
      .shape(.rectangle(center: [3, 4], size: size, cornerRadius: 0), .white),
    ]
    for turn in [0, 0.3, .pi / 4, 2] {
      let transform = DisplayTransform(offset: [951, 533], turn: turn)
      let pictures = [
        try await draw([.group(DisplayGroup(DisplayList([elements[0]]), transform: transform))]),
        try await draw([.group(DisplayGroup(DisplayList([elements[1]]), transform: transform))]),
      ]
      let differences = zip(pictures[0].pixels, pictures[1].pixels).map { abs($0 - $1).max() }
      #expect((differences.max() ?? 1) < 0.001, "\(turn)")
    }
  }

  /// `hugePicturesAreShown()` fails if a picture with more points than the graphics processor can
  /// hold is cut off or stops the app, or if light appears next to its edges.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func hugePicturesAreShown() async throws {
    let wide = try image(width: 20_000, height: 100) { x, y in
      [x < 10_000 ? 255 : 0, y < 50 ? 255 : 0, 0, 255]
    }
    let picture = try await draw([.picture(wide, center: [960, 540], size: [1800, 400])])
    let differences = picture.pixels.enumerated().map { place, found in
      let (x, y) = (place % 192, place / 192)
      let isInside = (6..<186).contains(x) && (34..<74).contains(y)
      let color = SIMD4<Float16>(x < 96 ? 1 : 0, y < 54 ? 1 : 0, 0, 1)
      let isBetween = (95...96).contains(x) || (50...57).contains(y)
      return isInside && isBetween ? 0 : abs(found - (isInside ? color : .zero)).max()
    }
    #expect((differences.max() ?? 1) < 0.002)
  }

  /// `everySizeIsPossible(size:isSeen:)` fails if a picture that is shown extremely small or large
  /// leaves pixels that hold no color, or if one that is only very large disappears.
  ///
  /// - Parameters:
  ///   - size: `Double`. The width of the picture in units.
  ///   - isSeen: `Bool?`. If it covers everything, or `nil` if that does not matter.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(
    arguments: [
      (1e-300, false), (1e-9, false), (1e4, true), (1e6, true), (1e12, nil), (1e38, nil),
      (1e300, nil),
    ] as [(Double, Bool?)])
  func everySizeIsPossible(size: Double, isSeen: Bool?) async throws {
    let white = try image(width: 300, height: 200) { _, _ in SIMD4(repeating: 255) }
    let content = DisplayElement.picture(white, center: [size / 9, 0], size: [size, size * 0.7])
    let transform = DisplayTransform(offset: [500, 500], turn: 0.3)
    let picture = try await draw([
      .group(DisplayGroup(DisplayList([content]), transform: transform))
    ])
    #expect(picture.pixels.allSatisfy { (0...1).contains($0.w) && (0...1).contains($0.x) })
    if let isSeen { #expect(picture.pixels.allSatisfy { ($0.w > 0.999) == isSeen }) }
  }

  /// `imagesAreReadSparingly(width:height:)` fails if a large logo that is shown small takes most
  /// of the time of a frame, or if too few points of an image are read, so that it looks coarse.
  ///
  /// - Parameters:
  ///   - width: `Int`. The width of an image.
  ///   - height: `Int`. Its height.
  /// - Throws: `any Error`. If Core Graphics cannot create the image.
  @Test(arguments: [(160, 160), (1_000, 1_000), (6_000, 4_000), (30_000, 200)])
  func imagesAreReadSparingly(width: Int, height: Int) throws {
    let provider = try #require(CGDataProvider(data: Data(count: width * height) as CFData))
    let image = try #require(
      unsafe CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(), provider: provider,
        decode: nil, shouldInterpolate: true, intent: .defaultIntent))
    let levels = ImageLevels(of: image)
    for pixels in [2.0, 5, 20, 100, 300, 800, 4_000] {
      let shown = SIMD2(pixels, pixels * Double(height) / Double(width))
      let numbers = levels.numbers(for: shown)
      let (covered, points) = (numbers.x / shown.x, numbers.x * numbers.y)
      #expect(covered < 16 || numbers.x <= 64, "\(pixels)")
      #expect(covered < 4 || points <= 1_048_576, "\(pixels)")
      #expect(covered >= 2 || numbers.z == 0, "\(pixels)")
    }
  }

  /// `imagesAreUsedAgain()` fails if an image is prepared again in every frame, or if two images
  /// are exchanged.
  ///
  /// - Throws: `any Error`. If there is no graphics processor.
  @Test func imagesAreUsedAgain() throws {
    var store = ImageStore(on: try #require(MTLCreateSystemDefaultDevice()))
    let images = try [UInt8(255), 100, 0].map { red in
      try image(width: 9, height: 9) { _, _ in [red, 0, 0, 255] }
    }
    let textures = try (images + images).map { image in
      try store.texture(of: UsedImage(element: 0, image: image, levels: ImageLevels(of: image)))
    }
    let names = textures.map(ObjectIdentifier.init)
    #expect(names[..<3] == names[3...] && Set(names).count == 3)
  }
}
