// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `TextStyle` is how the letters of a text look.
///
/// ## Purpose
///
/// Two texts with the same style can share their letters. The color is not a part of it, because
/// it changes nothing about the letters.
public struct TextStyle: Sendable, Hashable {
  /// `Weight` is how thick the lines of the letters are.
  ///
  /// ## Purpose
  ///
  /// Thin letters disappear in front of a moving picture, so numbers need more weight than labels.
  public enum Weight: Sendable {
    /// `regular` is for longer texts.
    case regular

    /// `medium` is a little thicker, for small labels.
    case medium

    /// `semibold` is clearly thicker, for headings.
    case semibold

    /// `bold` is for numbers that are read in passing.
    case bold

    /// `strength` is the weight as Apple's fonts state it.
    ///
    /// `Double`. From -1, the thinnest, to 1. The steps are those of Apple's own text.
    var strength: Double {
      switch self {
      case .regular: 0
      case .medium: 0.23
      case .semibold: 0.3
      case .bold: 0.4
      }
    }
  }

  /// `size` is the size of the font.
  ///
  /// `Double`. In units of 1/1080 of the picture's shorter side. Capital letters are about 0.7
  /// times as high.
  ///
  /// Every size of a font has letters of its own, and preparing them takes time. A text that grows
  /// or shrinks while it is shown should therefore keep its size, and its group should be scaled.
  public let size: Double

  /// `weight` is how thick the lines are.
  ///
  /// `Weight`. Used for all letters of the text.
  public let weight: Weight

  /// `family` is the name of the font.
  ///
  /// `String?`. `nil` for the font of macOS. This is also used if the font is not installed.
  public let family: String?

  /// `init(size:weight:family:)` describes how a text looks.
  ///
  /// - Parameters:
  ///   - size: `Double`. The size of the font, in the units of the overlay.
  ///   - weight: `Weight`. How bold it is. A font that does not have this weight uses the nearest
  ///     one.
  ///   - family: `String?`. The name of the font. `nil` for the font of macOS.
  public init(size: Double, weight: Weight = .regular, family: String? = nil) {
    (self.size, self.weight, self.family) = (size, weight, family)
  }

  /// `sized(_:)` is the same style in another size.
  ///
  /// - Parameter size: `Double`. The size of the font.
  /// - Returns: `TextStyle`. With the same font and weight.
  func sized(_ size: Double) -> TextStyle {
    TextStyle(size: size, weight: weight, family: family)
  }
}
