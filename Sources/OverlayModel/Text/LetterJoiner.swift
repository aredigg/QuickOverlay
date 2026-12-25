// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import OverlayFoundation

/// `LetterJoiner` makes one shape of letters that are connected.
///
/// ## Purpose
///
/// In many scripts, such as Arabic and Hindi, the letters of a word overlap. If each were drawn on
/// its own, a text that is half transparent would have a dark spot at every connection. Letters
/// that only touch would have a thin gap.
///
/// Words are kept, because they often stay the same while the number next to them changes.
struct LetterJoiner {
  /// `reach` is how far apart letters may be and still count as touching.
  ///
  /// `SIMD2<Double>`. To the right. Is larger than what is lost when places are rounded.
  private static let reach = SIMD2(0.01, 0)

  /// `words` holds the shapes of letters that stand close together.
  ///
  /// `RecentValues<[TextLine.Letter], [TextLine.Letter]>`. Both count from the first letter.
  private var words = RecentValues<[TextLine.Letter], [TextLine.Letter]>(limit: 1_000)

  /// `joined(_:)` joins the letters of a line where necessary.
  ///
  /// Takes up to half a millisecond for a new word whose letters are connected.
  ///
  /// - Parameter letters: `[TextLine.Letter]`. The letters, each with its own shape.
  /// - Returns: `[TextLine.Letter]`. Letters that neither overlap nor touch. Their places are
  ///   rounded.
  mutating func joined(_ letters: [TextLine.Letter]) -> [TextLine.Letter] {
    Self.groups(of: letters, where: Self.areClose).flatMap { group in
      let start = group[0].position
      let word = group.map { $0.moved(by: -start) }
      let shapes =
        word.count == 1
        ? word
        : words.value(for: word) { Self.groups(of: word, where: Self.touch).map(Self.merged) }
      return shapes.map { $0.moved(by: start) }
    }
  }

  /// `groups(of:where:)` finds out which letters belong together.
  ///
  /// - Parameters:
  ///   - letters: `[TextLine.Letter]`. From left to right.
  ///   - belong: `(TextLine.Letter, TextLine.Letter) -> Bool`. Tells if two letters belong
  ///     together. The second one comes later in the line.
  /// - Returns: `[[TextLine.Letter]]`. The same letters. Two are in the same group if they belong
  ///   together, or if there are others between them that connect them.
  private static func groups(
    of letters: [TextLine.Letter], where belong: (TextLine.Letter, TextLine.Letter) -> Bool
  ) -> [[TextLine.Letter]] {
    var groups: [[TextLine.Letter]] = []
    for letter in letters {
      var joined: [TextLine.Letter] = []
      groups.removeAll { group in
        guard group.contains(where: { belong($0, letter) }) else { return false }
        joined += group
        return true
      }
      groups.append(joined + [letter])
    }
    return groups
  }

  /// `areClose(_:_:)` compares the rectangles around two letters.
  ///
  /// Is very fast, and sorts out almost all letters that are not connected.
  ///
  /// - Parameters:
  ///   - one: `TextLine.Letter`. A letter.
  ///   - next: `TextLine.Letter`. A later one.
  /// - Returns: `Bool`. `false` if they surely do not touch.
  private static func areClose(_ one: TextLine.Letter, _ next: TextLine.Letter) -> Bool {
    let place = next.position - reach - one.position
    let starts = place + next.outline.topLeft .<= one.outline.bottomRight
    let ends = place + next.outline.bottomRight .>= one.outline.topLeft
    return all(starts .& ends)
  }

  /// `touch(_:_:)` compares the shapes of two letters.
  ///
  /// - Parameters:
  ///   - one: `TextLine.Letter`. A letter.
  ///   - next: `TextLine.Letter`. A later one.
  /// - Returns: `Bool`. `true` if they overlap or touch.
  private static func touch(_ one: TextLine.Letter, _ next: TextLine.Letter) -> Bool {
    areClose(one, next)
      && one.outline.path(at: one.position)
        .intersects(next.outline.path(at: next.position - reach), using: .winding)
  }

  /// `merged(_:)` makes one shape of several.
  ///
  /// - Parameter letters: `[TextLine.Letter]`. At least one.
  /// - Returns: `TextLine.Letter`. A shape that covers the same.
  private static func merged(_ letters: [TextLine.Letter]) -> TextLine.Letter {
    guard letters.count > 1 else { return letters[0] }
    let path = CGMutablePath()
    for letter in letters { path.addPath(letter.outline.path(at: letter.position)) }
    return TextLine.Letter(outline: Outline(path), position: .zero)
  }
}
