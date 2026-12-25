// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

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
  public struct Letter: Sendable, Equatable {
    /// `outline` is the shape of the letter.
    ///
    /// `Outline`. Its zero point is at the left, at the foot of the letter.
    public let outline: Outline

    /// `position` is where the zero point of the letter goes.
    ///
    /// `SIMD2<Double>`. To the right and down from where the line begins.
    public let position: SIMD2<Double>
  }

  /// `text` is what the line says.
  ///
  /// `String`. As the item stated it.
  public let text: String

  /// `style` is how the letters look.
  ///
  /// `TextStyle`. The same for the whole line.
  public let style: TextStyle

  /// `letters` holds everything that has to be drawn.
  ///
  /// `[Letter]`. From left to right. Spaces are not included. There can be more or fewer than in
  /// ``text``, because some letters are drawn as one, and others as several.
  public let letters: [Letter]

  /// `width` is how much space the line needs.
  ///
  /// `Double`. In the same units as the size. Spaces at the end count.
  public let width: Double

  /// `capitalHeight` is how high a capital letter is.
  ///
  /// `Double`. In the same units as the size. Digits are as high in most fonts, so this is what
  /// numbers are centered by.
  public let capitalHeight: Double
}
