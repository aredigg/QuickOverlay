// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import CoreText
import Foundation
import OverlayModel
import TestSupport
import Testing

@testable import OverlayRendering

/// `TextEdgeTests` guards how text looks, down to single pixels.
@Suite(.usesFonts) struct TextEdgeTests {
  /// `textLooksLikeApples(_:size:turn:scale:limit:)` fails if a letter is missing, has the wrong
  /// shape, or stands in the wrong place, also after the text was turned or enlarged.
  ///
  /// Core Text draws the same line on its own, so it says how the text must look. The text is
  /// drawn on a layer, so a layer that is too small is noticed as well.
  ///
  /// One of the texts has characters that stand for numbers but are no digits, such as the Chinese
  /// one for a hundred million. Texts with emoji have a higher limit, because Core Text moves emoji
  /// to whole pixels.
  ///
  /// - Parameters:
  ///   - text: `String`. What to draw.
  ///   - size: `Double`. The size of the font in pixels.
  ///   - turn: `Double`. The angle of the text in radians.
  ///   - scale: `Double`. How much the finished text is enlarged.
  ///   - limit: `Double`. How much of a single pixel may be wrong.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(
    arguments: [
      ("Speed 48,7 km/h", 7, 0, 1, 0.04), ("Ångström q̂́ fi", 23.4, 0, 1, 0.04),
      ("Рух 速度", 41, 0, 1, 0.04), ("128", 100, 0, 1, 0.04), ("4̄½ m² 億", 41, 0, 1, 0.04),
      ("سرعة दिल्ली", 41, 0, 1, 0.04),
      ("km/h", 7, 0, 9.3, 0.04), ("bpm", 90, 0, 0.17, 0.04), ("AVATAR 7.4", 31, -0.4, 1, 0.1),
      ("🚴 48,7 🏔", 23.4, 0, 1, 0.13), ("❤️ 128", 2.3, 0, 12.5, 0.13),
      ("👩🏻‍❤️‍👨🏿 🇳🇴", 41, -0.4, 1, 0.13),
    ] as [(String, Double, Double, Double, Double)])
  func textLooksLikeApples(
    _ text: String, size: Double, turn: Double, scale: Double, limit: Double
  ) async throws {
    let picture = try #require(PictureSize(width: 240, height: 135))
    let unit = 1080 / Double(picture.height)
    let place = SIMD2(10.3, 100.6)
    let line = Typesetter().line(text, style: TextStyle(size: size * unit))
    let everything = DisplayShape.rectangle(center: .zero, size: [1e6, 1e6], cornerRadius: 0)
    let group = DisplayGroup(
      DisplayList([.text(line, at: .zero, .white)]),
      transform: DisplayTransform(offset: place * unit, turn: turn, scale: scale),
      clip: everything)
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let drawn = try await renderer.picture(of: DisplayList([.group(group)]), size: picture)
    let equalDigits = [
      kCTFontFeatureTypeIdentifierKey: kNumberSpacingType,
      kCTFontFeatureSelectorIdentifierKey: kMonospacedNumbersSelector,
    ]
    let font = CTFontCreateCopyWithAttributes(
      try #require(CTFontCreateUIFontForLanguage(.system, size * unit, nil)), 0, nil,
      CTFontDescriptorCreateWithAttributes(
        [kCTFontFeatureSettingsAttribute: [equalDigits]] as CFDictionary))
    let exact = try ExactPicture(width: picture.width, height: picture.height, detail: 8) {
      context in
      let key = NSAttributedString.Key(kCTFontAttributeName as String)
      let string = NSAttributedString(
        string: text,
        attributes: [
          key: font,
          NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ])
      context.setShouldSmoothFonts(false)
      context.setShouldSubpixelQuantizeFonts(false)
      context.translateBy(x: place.x, y: place.y)
      context.rotate(by: turn)
      context.scaleBy(x: scale / unit, y: scale / unit)
      context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
      CTLineDraw(CTLineCreateWithAttributedString(string), context)
    }
    let (largest, average) = exact.differences(from: drawn)
    #expect(largest < limit)
    #expect(average < limit / 10)
  }

  /// `growingTextNeverJumps()` fails if a text changes its look at the size where its letters are
  /// prepared again.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func growingTextNeverJumps() async throws {
    let size = try #require(PictureSize(width: 240, height: 135))
    let line = Typesetter().line("8gØ&", style: TextStyle(size: 100))
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    var details: Set<Int> = []
    var pictures: [DrawnPicture] = []
    for scale in [3.999_99, 4.000_01] {
      let group = DisplayGroup(
        DisplayList([.text(line, at: [10, 200], .white)]), transform: DisplayTransform(scale: scale)
      )
      pictures.append(try await renderer.picture(of: DisplayList([.group(group)]), size: size))
      let letter = try #require(line.letters.first)
      details.insert(OutlineGrid(around: letter.outline, scale: scale * size.scale).detail)
    }
    let differences = zip(pictures[0].pixels, pictures[1].pixels).map { abs($0.w - $1.w) }
    #expect(details.count == 2)
    #expect((differences.max() ?? 1) < 0.002)
  }

  /// `fadedTextIsEven()` fails if a text that is half transparent has dark spots where its letters
  /// are connected.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func fadedTextIsEven() async throws {
    let typesetter = Typesetter()
    let texts = ["السرعة العربية", "नमस्ते दिल्ली", "বাংলাদেশ", "ความเร็วปัจจุบัน", "မြန်မာ"]
    let color = DisplayColor(red: 1, green: 1, blue: 1, opacity: 0.5)
    let list = DisplayList(
      texts.enumerated().map { number, text in
        let line = typesetter.line(text, style: TextStyle(size: 170))
        return .text(line, at: [40, 180 * Double(number + 1)], color)
      })
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(PictureSize(width: 240, height: 135))
    let picture = try await renderer.picture(of: list, size: size)
    #expect(picture.pixels.count { $0.w > 0.499 } > 700)
    #expect(picture.pixels.allSatisfy { $0.w < 0.501 })
  }
}
