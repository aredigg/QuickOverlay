// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import CoreGraphics

/// `TextLine` is a line of text with every letter in its place.
///
/// ## Purpose
///
/// An item must know how wide a number is to put the unit next to it. The drawing engine must then
/// use exactly the same letters. Both read them from here, so the text is arranged only once.
public struct TextLine: Sendable, Equatable {
  /// `Letter` is one letter in its place.
  ///
  /// ## Purpose
  ///
  /// The same letter often occurs many times, so its shape is shared and only the place is new.
  public struct Letter: Sendable, Hashable {
    /// `outline` is the shape of the letter.
    ///
    /// `Outline`. Its zero point is at the left, at the foot of the letter.
    public let outline: Outline

    /// `position` is where the zero point of the letter goes.
    ///
    /// `SIMD2<Double>`. To the right and down from where the line begins.
    public let position: SIMD2<Double>

    /// `moved(by:)` puts the letter somewhere else.
    ///
    /// - Parameter distance: `SIMD2<Double>`. To the right and down.
    /// - Returns: `Letter`. The same shape. Its new place is rounded in the same way as all
    ///   lengths.
    func moved(by distance: SIMD2<Double>) -> Letter {
      let place = position + distance
      return Letter(
        outline: outline, position: SIMD2(TextLine.steady(place.x), TextLine.steady(place.y)))
    }
  }

  /// `Picture` is a character with its own colors, such as an emoji.
  ///
  /// ## Purpose
  ///
  /// Such a character has no outline. The font holds a picture of it instead.
  public struct Picture: Sendable, Hashable {
    /// `image` is what the character looks like.
    ///
    /// `CGImage`. The same one for all sizes, as long as the same ``Typesetter`` is used. Two
    /// pictures are equal only if they share it.
    public let image: CGImage

    /// `center` is where the middle of the picture goes.
    ///
    /// `SIMD2<Double>`. To the right and down from where the line begins.
    public let center: SIMD2<Double>

    /// `size` is the width and the height that the picture fills.
    ///
    /// `SIMD2<Double>`. In the same units as the size of the text.
    public let size: SIMD2<Double>
  }

  /// `text` is what the line says.
  ///
  /// `String`. As the item stated it.
  public let text: String

  /// `style` is how the letters look.
  ///
  /// `TextStyle`. The same for the whole line.
  public let style: TextStyle

  /// `letters` holds everything that is drawn in the color of the text.
  ///
  /// `[Letter]`. Almost from left to right. Spaces and emoji are not included. There can be more or
  /// fewer than in ``text``, because some letters are drawn as several, and those that are
  /// connected are drawn as one. They never overlap.
  public let letters: [Letter]

  /// `pictures` holds the characters that have their own colors.
  ///
  /// `[Picture]`. From left to right. The color of the text changes only how transparent they are.
  public let pictures: [Picture]

  /// `width` is how much space the line needs.
  ///
  /// `Double`. In the same units as the size. Spaces at the end count.
  public let width: Double

  /// `capitalHeight` is how high a capital letter is.
  ///
  /// `Double`. In the same units as the size. Digits are as high in most fonts, so this is what
  /// numbers are centered by.
  public let capitalHeight: Double

  /// `steady(_:)` rounds a length to 1/1024 of a unit.
  ///
  /// Core Text gives a letter a slightly different width when it sees it again. Nobody can see the
  /// difference, but a preview and an export would not be exactly equal.
  ///
  /// - Parameter length: `Double`. A length from Core Text.
  /// - Returns: `Double`. The rounded length.
  static func steady(_ length: Double) -> Double {
    (length * 1024).rounded() / 1024
  }
}
