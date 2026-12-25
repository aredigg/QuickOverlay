// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreText
import Foundation
import OverlayFoundation

/// `Typesetter` turns texts into letters that can be drawn.
///
/// ## Purpose
///
/// Apple's Core Text knows how all scripts are written, and where to find letters that a font
/// lacks. Its objects cannot be shared between threads, so they stay in here. What comes out can.
///
/// Lines and letters are kept as long as they are used, because the same ones are needed in almost
/// every frame. Every thread that builds display lists needs a typesetter of its own.
public final class Typesetter {
  /// `Request` is a text in a certain style.
  ///
  /// ## Purpose
  ///
  /// Finds a line that was arranged before.
  private struct Request: Hashable {
    /// `text` is what the line says.
    ///
    /// `String`. One line.
    let text: String

    /// `style` is how the letters look.
    ///
    /// `TextStyle`. The same for the whole line.
    let style: TextStyle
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

  /// `lines` holds the lines that were arranged last.
  ///
  /// `RecentValues<Request, TextLine>`. Labels stay, and numbers often come back.
  private var lines = RecentValues<Request, TextLine>(limit: 2_000)

  /// `init()` creates a typesetter that has not seen any text yet.
  public init() {}

  /// `line(_:style:)` arranges a text in one line.
  ///
  /// Takes about 20 µs for a new text, and almost nothing for one that was used recently.
  ///
  /// - Parameters:
  ///   - text: `String`. What the line says.
  ///   - style: `TextStyle`. How the letters look.
  /// - Returns: `TextLine`. The letters and the size of the line. The same text and style always
  ///   give the same line.
  public func line(_ text: String, style: TextStyle) -> TextLine {
    lines.value(for: Request(text: text, style: style)) { arranged(text, style: style) }
  }

  /// `arranged(_:style:)` lets Core Text arrange a text.
  ///
  /// - Parameters:
  ///   - text: `String`. What the line says.
  ///   - style: `TextStyle`. How the letters look.
  /// - Returns: `TextLine`. A new line.
  private func arranged(_ text: String, style: TextStyle) -> TextLine {
    let font = fonts.value(for: style) { Self.font(for: style) }
    let key = NSAttributedString.Key(kCTFontAttributeName as String)
    let line = CTLineCreateWithAttributedString(
      NSAttributedString(string: text, attributes: [key: font]))
    let runs = CTLineGetGlyphRuns(line) as? [CTRun] ?? []
    return TextLine(
      text: text, style: style, letters: runs.flatMap { letters(in: $0, usually: font) },
      width: Self.steady(CTLineGetTypographicBounds(line, nil, nil, nil)),
      capitalHeight: CTFontGetCapHeight(font))
  }

  /// `letters(in:usually:)` reads a part of a line in which all letters have the same font.
  ///
  /// - Parameters:
  ///   - run: `CTRun`. The part of the line.
  ///   - font: `CTFont`. The font of the style. Core Text chooses another one for letters that it
  ///     lacks.
  /// - Returns: `[TextLine.Letter]`. The letters that have a shape.
  private func letters(in run: CTRun, usually font: CTFont) -> [TextLine.Letter] {
    let count = CTRunGetGlyphCount(run)
    var glyphs = [CGGlyph](repeating: 0, count: count)
    var places = [CGPoint](repeating: .zero, count: count)
    unsafe CTRunGetGlyphs(run, CFRange(), &glyphs)
    unsafe CTRunGetPositions(run, CFRange(), &places)
    let chosen = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName]
    let font = if case let chosen as CTFont = chosen { chosen } else { font }
    return zip(glyphs, places).compactMap { glyph, place in
      let outline = outline(of: Sign(font: font, glyph: glyph))
      guard !outline.curves.isEmpty else { return nil }
      return TextLine.Letter(
        outline: outline, position: SIMD2(Self.steady(place.x), Self.steady(-place.y)))
    }
  }

  /// `outline(of:)` finds the shape of a letter.
  ///
  /// - Parameter sign: `Sign`. The letter and its font.
  /// - Returns: `Outline`. Empty for spaces.
  private func outline(of sign: Sign) -> Outline {
    outlines.value(for: sign) {
      let path = withUnsafePointer(to: Self.upright) { upright in
        unsafe CTFontCreatePathForGlyph(sign.font, sign.glyph, upright)
      }
      return Outline(path ?? CGMutablePath())
    }
  }

  /// `steady(_:)` rounds a length to 1/1024 of a unit.
  ///
  /// Core Text gives a letter a slightly different width when it sees it again. Nobody can see the
  /// difference, but a preview and an export would not be exactly equal.
  ///
  /// - Parameter length: `Double`. A length from Core Text.
  /// - Returns: `Double`. The rounded length.
  private static func steady(_ length: Double) -> Double {
    (length * 1024).rounded() / 1024
  }

  /// `font(for:)` creates the system font in a certain style.
  ///
  /// - Parameter style: `TextStyle`. The size and the weight.
  /// - Returns: `CTFont`. The font that Apple uses for its own texts.
  private static func font(for style: TextStyle) -> CTFont {
    let base =
      CTFontCreateUIFontForLanguage(.system, style.size, nil)
      ?? CTFontCreateWithName("Helvetica" as CFString, style.size, nil)
    let traits = [kCTFontTraitsAttribute: [kCTFontWeightTrait: style.weight.strength]]
    let wanted = CTFontDescriptorCreateWithAttributes(traits as CFDictionary)
    return CTFontCreateCopyWithAttributes(base, style.size, nil, wanted)
  }
}
