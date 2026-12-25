// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `DigitSet` holds the ten digits of a script in one style.
///
/// ## Purpose
///
/// A speed changes many times a second, and the whole number would jump sideways if its digits had
/// different widths. Many fonts have digits of equal width, but not all, and some move pairs such
/// as 11 closer together. A text is therefore arranged with the widest digit in place of all
/// others. Afterwards, each digit is put in the middle of its place.
struct DigitSet {
  /// `Digit` is a character that stands for a number from 0 to 9.
  ///
  /// ## Purpose
  ///
  /// Many scripts have digits of their own. This tells which one a digit belongs to.
  struct Digit {
    /// `zero` is the digit for 0 in the same script.
    ///
    /// `Unicode.Scalar`. The other nine follow it in the order of their value.
    let zero: Unicode.Scalar

    /// `value` is the number that the digit stands for.
    ///
    /// `Int`. From 0 to 9.
    let value: Int

    /// `init(_:)` recognizes a digit.
    ///
    /// The result is `nil` if the character is anything else, also if it is a digit with a mark
    /// or a frame.
    ///
    /// - Parameter character: `Character`. A character of a text.
    init?(_ character: Character) {
      let scalars = character.unicodeScalars
      guard scalars.count == 1, let scalar = scalars.first,
        scalar.properties.numericType == .decimal, let number = scalar.properties.numericValue,
        let zero = Unicode.Scalar(scalar.value - UInt32(number))
      else { return nil }
      self.zero = zero
      value = Int(number)
    }
  }

  /// `widest` is the digit that needs most space.
  ///
  /// `Character`. Stands in for all others while a text is arranged.
  let widest: Character

  /// `letters` holds the shapes of all digits.
  ///
  /// `[TextLine.Letter?]`. From 0 to 9. The position tells how far to the right of the widest one
  /// a digit begins if both have the same middle. `nil` if there is nothing to draw.
  let letters: [TextLine.Letter?]

  /// `init(from:arrangedBy:)` measures the digits of a script.
  ///
  /// - Parameters:
  ///   - zero: `Unicode.Scalar`. The digit for 0.
  ///   - arrange: `(String) -> TextArranger.Arrangement`. Arranges a text in the style.
  init(from zero: Unicode.Scalar, arrangedBy arrange: (String) -> TextArranger.Arrangement) {
    let digits = (0..<10).compactMap { Unicode.Scalar(zero.value + $0) }.map(Character.init)
    let arrangements = digits.map { arrange(String($0)) }
    let width = arrangements.map(\.width).max() ?? 0
    let place = arrangements.firstIndex { $0.width == width } ?? 0
    widest = digits[place]
    letters = arrangements.map { digit in
      digit.letters.first?.moved(by: [(width - digit.width) / 2, 0])
    }
  }
}
