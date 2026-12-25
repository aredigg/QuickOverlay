// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreText
import OverlayFoundation

/// `EmojiPainter` makes pictures of characters that have their own colors.
///
/// ## Purpose
///
/// Emoji have no outlines. Apple's font holds a few pictures of each, and the largest one is good
/// for all sizes of text. It is therefore taken from the font only once.
struct EmojiPainter {
  /// `Emoji` is a character in a certain font.
  ///
  /// ## Purpose
  ///
  /// Finds a picture that was made before.
  private struct Emoji: Hashable {
    /// `font` is the font in the size at which the picture is made.
    ///
    /// `CTFont`. Two fonts are equal if they were created in the same way.
    let font: CTFont

    /// `glyphs` holds the numbers of the parts in the font.
    ///
    /// `[CGGlyph]`. Usually one.
    let glyphs: [CGGlyph]
  }

  /// `size` is the size of text at which pictures are made.
  ///
  /// `Double`. The largest pictures in Apple's font have 160 × 160 pixels. They come out unchanged
  /// at this size.
  private static let size = 160.0

  /// `images` holds the pictures that are in use.
  ///
  /// `RecentValues<Emoji, CGImage?>`. Each needs 200 KB. `nil` if there is not enough memory.
  private var images = RecentValues<Emoji, CGImage?>(limit: 100)

  /// `picture(of:in:at:)` finds the picture of a character and its place in a line.
  ///
  /// Takes up to a millisecond if the picture has to be made.
  ///
  /// - Parameters:
  ///   - glyphs: `[CGGlyph]`. The parts of the character. They lie on top of each other.
  ///   - font: `CTFont`. The font in the size of the text.
  ///   - place: `CGPoint`. Where the character begins, to the right and up from where the line
  ///     begins.
  /// - Returns: `TextLine.Picture?`. `nil` if there is nothing to see.
  mutating func picture(
    of glyphs: [CGGlyph], in font: CTFont, at place: CGPoint
  ) -> TextLine.Picture? {
    let space = Self.space(of: glyphs, in: font)
    guard !space.isEmpty else { return nil }
    let large = CTFontCreateCopyWithAttributes(font, Self.size, nil, nil)
    let image = images.value(for: Emoji(font: large, glyphs: glyphs)) {
      Self.image(of: glyphs, in: large)
    }
    return image.map { image in
      TextLine.Picture(
        image: image,
        center: SIMD2(
          TextLine.steady(place.x + space.midX), TextLine.steady(-place.y - space.midY)),
        size: SIMD2(TextLine.steady(space.width), TextLine.steady(space.height)))
    }
  }

  /// `space(of:in:)` finds the rectangle that a character fills.
  ///
  /// It is larger in small texts than the size of the font lets expect, so it must be asked for in
  /// each size.
  ///
  /// - Parameters:
  ///   - glyphs: `[CGGlyph]`. The parts of the character.
  ///   - font: `CTFont`. The font.
  /// - Returns: `CGRect`. To the right and up from where the character begins.
  private static func space(of glyphs: [CGGlyph], in font: CTFont) -> CGRect {
    unsafe CTFontGetBoundingRectsForGlyphs(font, .default, glyphs, nil, glyphs.count)
  }

  /// `image(of:in:)` draws a character.
  ///
  /// - Parameters:
  ///   - glyphs: `[CGGlyph]`. The parts of the character. The last one is in front.
  ///   - font: `CTFont`. The font in the size of the picture.
  /// - Returns: `CGImage?`. As large as the space that the character fills. Its numbers are
  ///   amounts of light, so nothing is lost. `nil` if there is not enough memory.
  private static func image(of glyphs: [CGGlyph], in font: CTFont) -> CGImage? {
    let space = space(of: glyphs, in: font)
    let (width, height) = (Int(space.width.rounded()), Int(space.height.rounded()))
    let format = CGBitmapInfo(
      alpha: .premultipliedLast, component: .float, byteOrder: .order16Little)
    guard let light = CGColorSpace(name: CGColorSpace.extendedLinearSRGB),
      let context = unsafe CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 16, bytesPerRow: 0,
        space: light, bitmapInfo: format)
    else { return nil }
    let places = glyphs.map { _ in CGPoint(x: -space.minX, y: -space.minY) }
    unsafe CTFontDrawGlyphs(font, glyphs, places, glyphs.count, context)
    return context.makeImage()
  }
}
