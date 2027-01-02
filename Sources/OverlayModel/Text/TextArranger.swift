// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreText
import Foundation
import OverlayFoundation

/// `TextArranger` lets Core Text choose the letters of a text and place them.
///
/// ## Purpose
///
/// Apple's Core Text knows how all scripts are written, and where to find letters that a font
/// lacks. Its objects cannot be shared between threads, so they stay in here. What comes out can.
struct TextArranger {
  /// `Arrangement` is a text with a place for every letter.
  ///
  /// ## Purpose
  ///
  /// Remembers which part of the text a letter comes from, so that it can be exchanged.
  struct Arrangement {
    /// `letters` holds everything that has an outline.
    ///
    /// `[TextLine.Letter]`. From left to right, also if the text is read the other way. Their
    /// places are not rounded.
    var letters: [TextLine.Letter]

    /// `origins` tells where in the text each letter comes from.
    ///
    /// `[Int]`. One for each letter. Counted in the units of UTF-16.
    var origins: [Int]

    /// `pictures` holds everything that has its own colors.
    ///
    /// `[TextLine.Picture]`. From left to right. Their places are rounded.
    var pictures: [TextLine.Picture]

    /// `width` is how much space the text needs.
    ///
    /// `Double`. In the same units as the size. It is rounded.
    let width: Double

    /// `capitalHeight` is how high a capital letter is.
    ///
    /// `Double`. In the same units as the size.
    let capitalHeight: Double
  }

  /// `Sign` is one letter of one font.
  ///
  /// ## Purpose
  ///
  /// Finds a shape that was made before.
  private struct Sign: Hashable {
    /// `font` is the font in its exact size.
    ///
    /// `CTFont`. Two fonts are equal if they were created in the same way.
    let font: CTFont

    /// `glyph` is the number of the shape in the font.
    ///
    /// `CGGlyph`. Means something only together with the font.
    let glyph: CGGlyph
  }

  /// `upright` turns shapes over, because fonts count upwards and pictures downwards.
  ///
  /// `CGAffineTransform`. Mirrors at the foot of the letters.
  private static let upright = CGAffineTransform(scaleX: 1, y: -1)

  /// `fonts` holds the fonts that are in use.
  ///
  /// `RecentValues<TextStyle, CTFont>`. An overlay uses about ten.
  private var fonts = RecentValues<TextStyle, CTFont>(limit: 100)

  /// `outlines` holds the shapes of the letters in use.
  ///
  /// `RecentValues<Sign, Outline>`. An overlay uses less than a hundred for each font.
  private var outlines = RecentValues<Sign, Outline>(limit: 5_000)

  /// `painter` makes pictures of emoji.
  ///
  /// `EmojiPainter`. Knows the ones that were used last.
  private var painter = EmojiPainter()

  /// `arrangement(of:style:)` places the letters of a text next to each other.
  ///
  /// Takes about 5 µs for a short Latin text, and up to 0.1 ms for an Arabic one.
  ///
  /// - Parameters:
  ///   - text: `String`. One line.
  ///   - style: `TextStyle`. How the letters look.
  /// - Returns: `Arrangement`. Everything that Core Text decides.
  mutating func arrangement(of text: String, style: TextStyle) -> Arrangement {
    let font = fonts.value(for: style) { Self.font(for: style) }
    let key = NSAttributedString.Key(kCTFontAttributeName as String)
    let line = CTLineCreateWithAttributedString(
      NSAttributedString(string: text, attributes: [key: font]))
    var arrangement = Arrangement(
      letters: [], origins: [], pictures: [],
      width: TextLine.steady(CTLineGetTypographicBounds(line, nil, nil, nil)),
      capitalHeight: CTFontGetCapHeight(font))
    for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
      add(run, usually: font, to: &arrangement)
    }
    return arrangement
  }

  /// `add(_:usually:to:)` reads a part of a line in which all letters have the same font.
  ///
  /// - Parameters:
  ///   - run: `CTRun`. The part of the line.
  ///   - font: `CTFont`. The font of the style. Core Text chooses another one for letters that it
  ///     lacks.
  ///   - arrangement: `inout Arrangement`. Gets everything that can be seen.
  private mutating func add(
    _ run: CTRun, usually font: CTFont, to arrangement: inout Arrangement
  ) {
    let count = CTRunGetGlyphCount(run)
    var glyphs = [CGGlyph](repeating: 0, count: count)
    var places = [CGPoint](repeating: .zero, count: count)
    var origins = [CFIndex](repeating: 0, count: count)
    unsafe CTRunGetGlyphs(run, CFRange(), &glyphs)
    unsafe CTRunGetPositions(run, CFRange(), &places)
    unsafe CTRunGetStringIndices(run, CFRange(), &origins)
    let chosen = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName]
    let font = if case let chosen as CTFont = chosen { chosen } else { font }
    if CTFontGetSymbolicTraits(font).contains(.traitColorGlyphs) {
      arrangement.pictures += pictures(of: glyphs, at: places, in: font)
      return
    }
    for number in 0..<count {
      let outline = outline(of: Sign(font: font, glyph: glyphs[number]))
      guard !outline.curves.isEmpty else { continue }
      let place = SIMD2(places[number].x, -places[number].y)
      arrangement.letters.append(TextLine.Letter(outline: outline, position: place))
      arrangement.origins.append(origins[number])
    }
  }

  /// `pictures(of:at:in:)` finds the pictures of characters with their own colors.
  ///
  /// Two persons with different colors of skin are two parts in the font. They lie on top of each
  /// other, and become one picture.
  ///
  /// - Parameters:
  ///   - glyphs: `[CGGlyph]`. The characters, or parts of them.
  ///   - places: `[CGPoint]`. Where each of them begins, to the right and up.
  ///   - font: `CTFont`. The font that holds the pictures.
  /// - Returns: `[TextLine.Picture]`. One for each place where something can be seen.
  private mutating func pictures(
    of glyphs: [CGGlyph], at places: [CGPoint], in font: CTFont
  ) -> [TextLine.Picture] {
    var characters: [(place: CGPoint, glyphs: [CGGlyph])] = []
    for (glyph, place) in zip(glyphs, places) {
      if characters.last?.place != place { characters.append((place, [])) }
      characters[characters.count - 1].glyphs.append(glyph)
    }
    return characters.compactMap { painter.picture(of: $0.glyphs, in: font, at: $0.place) }
  }

  /// `outline(of:)` finds the shape of a letter.
  ///
  /// - Parameter sign: `Sign`. The letter and its font.
  /// - Returns: `Outline`. Empty for spaces.
  private mutating func outline(of sign: Sign) -> Outline {
    outlines.value(for: sign) {
      let path = withUnsafePointer(to: Self.upright) { upright in
        unsafe CTFontCreatePathForGlyph(sign.font, sign.glyph, upright)
      }
      return Outline(path ?? CGMutablePath())
    }
  }

  /// `font(for:)` creates a font in a certain style.
  ///
  /// Asks for digits of equal width. Apple's fonts for most scripts have them.
  ///
  /// - Parameter style: `TextStyle`. The size and the weight.
  /// - Returns: `CTFont`. The font that Apple uses for its own texts, if the one of the style is
  ///   not installed.
  private static func font(for style: TextStyle) -> CTFont {
    let base =
      style.family.flatMap { FontFamily($0)?.font(weight: style.weight, size: style.size) }
      ?? systemFont(for: style)
    let digits = [
      kCTFontFeatureTypeIdentifierKey: kNumberSpacingType,
      kCTFontFeatureSelectorIdentifierKey: kMonospacedNumbersSelector,
    ]
    let wanted: [CFString: Any] = [kCTFontFeatureSettingsAttribute: [digits]]
    return CTFontCreateCopyWithAttributes(
      base, style.size, nil, CTFontDescriptorCreateWithAttributes(wanted as CFDictionary))
  }

  /// `systemFont(for:)` creates the font of macOS in a certain style.
  ///
  /// - Parameter style: `TextStyle`. The size and the weight.
  /// - Returns: `CTFont`. Without anything special for digits.
  private static func systemFont(for style: TextStyle) -> CTFont {
    let base =
      CTFontCreateUIFontForLanguage(.system, style.size, nil)
      ?? CTFontCreateWithName("Helvetica" as CFString, style.size, nil)
    let wanted: [CFString: Any] = [
      kCTFontTraitsAttribute: [kCTFontWeightTrait: style.weight.strength]
    ]
    return CTFontCreateCopyWithAttributes(
      base, style.size, nil, CTFontDescriptorCreateWithAttributes(wanted as CFDictionary))
  }
}
