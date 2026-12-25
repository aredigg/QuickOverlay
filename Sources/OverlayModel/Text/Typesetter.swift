// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `Typesetter` turns texts into letters that can be drawn.
///
/// ## Purpose
///
/// Numbers must change without moving anything around them, and quickly, because they do so in
/// almost every frame. The typesetter therefore arranges a text only once for all numbers of the
/// same length, and then exchanges the digits.
///
/// Lines and letters are kept as long as they are used. Every thread that builds display lists
/// needs a typesetter of its own.
public final class Typesetter {
  /// `Request` is a text in a certain style.
  ///
  /// ## Purpose
  ///
  /// Finds something that was made before for the same text.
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

  /// `Script` is a kind of digits in a certain style.
  ///
  /// ## Purpose
  ///
  /// Finds digits that were measured before.
  private struct Script: Hashable {
    /// `zero` is the digit for 0.
    ///
    /// `Unicode.Scalar`. Every script has another one.
    let zero: Unicode.Scalar

    /// `style` is how the digits look.
    ///
    /// `TextStyle`. The same as for the letters around them.
    let style: TextStyle
  }

  /// `arranger` asks Core Text where letters go.
  ///
  /// `TextArranger`. Knows the shapes of all letters in use.
  private var arranger = TextArranger()

  /// `digits` holds the digits that are in use.
  ///
  /// `RecentValues<Script, DigitSet>`. Usually one for each style.
  private var digits = RecentValues<Script, DigitSet>(limit: 100)

  /// `arrangements` holds texts in which the widest digit stands in for all others.
  ///
  /// `RecentValues<Request, TextArranger.Arrangement>`. One is enough for all numbers of the same
  /// length.
  private var arrangements = RecentValues<Request, TextArranger.Arrangement>(limit: 1_000)

  /// `joiner` makes one shape of letters that are connected.
  ///
  /// `LetterJoiner`. Knows the words that were used last.
  private var joiner = LetterJoiner()

  /// `lines` holds the lines that were finished last.
  ///
  /// `RecentValues<Request, TextLine>`. Labels stay, and numbers often come back.
  private var lines = RecentValues<Request, TextLine>(limit: 2_000)

  /// `init()` creates a typesetter that has not seen any text yet.
  public init() {}

  /// `line(_:style:)` arranges a text in one line.
  ///
  /// Takes about 20 µs for a new text, and much less if only its digits are new. Words whose
  /// letters are connected take longer when they are new, and so do emoji. A line that was used
  /// recently takes almost no time.
  ///
  /// - Parameters:
  ///   - text: `String`. What the line says.
  ///   - style: `TextStyle`. How the letters look.
  /// - Returns: `TextLine`. The letters and the size of the line. The same text and style always
  ///   give the same line. If only the digits differ, the width is the same as well. Empty if the
  ///   style has no size, because Core Text would then use a size of its own.
  public func line(_ text: String, style: TextStyle) -> TextLine {
    guard style.size > 0, style.size.isFinite else {
      return TextLine(
        text: text, style: style, letters: [], pictures: [], width: 0, capitalHeight: 0)
    }
    return lines.value(for: Request(text: text, style: style)) { finished(text, style: style) }
  }

  /// `finished(_:style:)` arranges a text without its digits, and then puts them in.
  ///
  /// - Parameters:
  ///   - text: `String`. What the line says.
  ///   - style: `TextStyle`. How the letters look.
  /// - Returns: `TextLine`. A new line.
  private func finished(_ text: String, style: TextStyle) -> TextLine {
    var pattern = ""
    var numbers: [Int: TextLine.Letter?] = [:]
    for character in text {
      if let digit = DigitSet.Digit(character) {
        let set = digits.value(for: Script(zero: digit.zero, style: style)) {
          DigitSet(from: digit.zero) { arranger.arrangement(of: $0, style: style) }
        }
        numbers[pattern.utf16.count] = set.letters[digit.value]
        pattern.append(set.widest)
      } else {
        pattern.append(character)
      }
    }
    let arrangement = arrangements.value(for: Request(text: pattern, style: style)) {
      arranger.arrangement(of: pattern, style: style)
    }
    let letters = zip(arrangement.letters, arrangement.origins).compactMap { letter, origin in
      guard let digit = numbers[origin] else { return letter }
      return digit?.moved(by: letter.position)
    }
    return TextLine(
      text: text, style: style, letters: joiner.joined(letters),
      pictures: arrangement.pictures, width: arrangement.width,
      capitalHeight: arrangement.capitalHeight)
  }
}
