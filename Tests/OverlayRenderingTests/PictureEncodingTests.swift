// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import OverlayModel
import OverlayRendering
import TestSupport
import Testing

/// `PictureEncodingTests` guards the numbers that end up in files.
@Suite(.usesFonts) struct PictureEncodingTests {
  /// `picture(of:encoding:)` draws a list.
  ///
  /// - Parameters:
  ///   - list: `DisplayList`. What to draw.
  ///   - encoding: `PictureEncoding`. What the numbers shall mean.
  /// - Returns: `DrawnPicture`. A small picture.
  /// - Throws: `any Error`. If this Mac cannot draw.
  private func picture(
    of list: DisplayList, encoding: PictureEncoding
  ) async throws -> DrawnPicture {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(PictureSize(width: 192, height: 108))
    return try await renderer.picture(of: list, size: size, encoding: encoding)
  }

  /// `colorsComeOutAsTyped(space:)` fails if a color in a file has other numbers than the user
  /// chose, or if both kinds of transparency are exchanged.
  ///
  /// - Parameter space: `DisplayColor.Space`. How the numbers are meant.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [DisplayColor.Space.sRGB, .displayP3])
  func colorsComeOutAsTyped(space: DisplayColor.Space) async throws {
    for typed: SIMD4<Double> in [[0.2, 0.55, 0.9, 0.6], [1, 0, 0.03, 1], [0.01, 1, 0, 0.1]] {
      let color = DisplayColor(
        red: typed.x, green: typed.y, blue: typed.z, opacity: typed.w, in: space)
      let everything = DisplayShape.rectangle(center: .zero, size: [9999, 9999], cornerRadius: 0)
      let list = DisplayList([.shape(everything, color)])
      let straight = try await picture(of: list, encoding: .encoded(space, .straight))
      let mixed = try await picture(of: list, encoding: .encoded(space, .premultiplied))
      for channel in 0..<4 {
        let expected = typed[channel] * (channel == 3 ? 1 : typed.w)
        #expect(abs(Double(straight.pixels[0][channel]) - typed[channel]) < 0.001)
        #expect(abs(Double(mixed.pixels[0][channel]) - expected) < 0.001)
      }
    }
  }

  /// `otherColorsAreConverted(from:to:name:)` fails if a color changes its look when a file cannot
  /// hold its own numbers.
  ///
  /// - Parameters:
  ///   - from: `DisplayColor.Space`. How the numbers of the color are meant.
  ///   - to: `DisplayColor.Space`. How those of the picture are meant.
  ///   - name: `String`. Apple's name for the latter.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [
    (DisplayColor.Space.sRGB, DisplayColor.Space.displayP3, CGColorSpace.displayP3 as String),
    (.displayP3, .sRGB, CGColorSpace.sRGB as String),
  ])
  func otherColorsAreConverted(
    from: DisplayColor.Space, to: DisplayColor.Space, name: String
  ) async throws {
    let light = try #require(CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
    let apple = try #require(CGColorSpace(name: name as CFString))
    for (red, green, blue) in [(1.0, 0.0, 0.0), (0.1, 0.9, 0.3), (0.6, 0.5, 0.4)] {
      let color = DisplayColor(red: red, green: green, blue: blue, in: from)
      let parts: [CGFloat] = [color.light.x, color.light.y, color.light.z, 1]
      let original = unsafe CGColor(colorSpace: light, components: parts)
      let converted = original?.converted(to: apple, intent: .relativeColorimetric, options: nil)
      let expected = try #require(converted?.components)
      let everything = DisplayShape.rectangle(center: .zero, size: [9999, 9999], cornerRadius: 0)
      let found = try await picture(
        of: DisplayList([.shape(everything, color)]), encoding: .encoded(to, .straight))
      for channel in 0..<3 {
        #expect(abs(Double(found.pixels[0][channel]) - expected[channel]) < 0.002)
      }
    }
  }

  /// `encodingChangesNothingElse()` fails if a file shows something else than the screen, for
  /// example when all layers are in use, or if soft edges get dark borders.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func encodingChangesNothingElse() async throws {
    let gold = DisplayColor(red: 1, green: 0.8, blue: 0.2, opacity: 0.8)
    var list = DisplayList([
      .text(Typesetter().line("48,7", style: TextStyle(size: 700)), at: [60, 700], gold)
    ])
    for number in 0..<6 {
      let place = SIMD2(Double(number) * 300, 900)
      list.add(.shape(.circle(center: place, radius: 170.3), gold))
      list = DisplayList([.group(DisplayGroup(list, opacity: 0.9))])
    }
    let light = try await picture(of: list, encoding: .light)
    let straight = try await picture(of: list, encoding: .encoded(.sRGB, .straight))
    let mixed = try await picture(of: list, encoding: .encoded(.sRGB, .premultiplied))
    #expect(light.pixels.count { $0.w > 0 && $0.w < 0.4 } > 100)
    #expect(light.encoding == .light && straight.encoding == .encoded(.sRGB, .straight))
    #expect(light.pixels.map(\.w) == straight.pixels.map(\.w))
    #expect(light.pixels.map(\.w) == mixed.pixels.map(\.w))
    #expect((straight.pixels + mixed.pixels).allSatisfy { $0.w > 0 || $0 == .zero })
    for (one, other) in zip(straight.pixels, mixed.pixels) where one.w > 0.01 {
      let (one, other) = (SIMD4<Float>(one), SIMD4<Float>(other))
      #expect(abs(one.x - 1) < 0.01 && abs(one.y - 0.8) < 0.01 && abs(one.z - 0.2) < 0.01)
      #expect(abs(other.y - one.y * one.w) < 0.001)
    }
  }
}
