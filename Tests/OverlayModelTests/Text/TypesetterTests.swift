// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import TestSupport
import Testing

/// `TypesetterTests` guards the way from a text to letters that can be drawn.
@Suite(.usesFonts) struct TypesetterTests {
  /// `extent(of:)` finds the space that the ink of a letter takes up.
  ///
  /// - Parameter letter: `TextLine.Letter`. A letter in a line.
  /// - Returns: `(left: Double, right: Double, top: Double, bottom: Double)`. Measured from where
  ///   the line begins. Up is negative.
  private func extent(
    of letter: TextLine.Letter
  ) -> (left: Double, right: Double, top: Double, bottom: Double) {
    let places = letter.outline.curves.map { $0.start + letter.position }
    return (
      places.map(\.x).min() ?? .nan, places.map(\.x).max() ?? .nan,
      places.map(\.y).min() ?? .nan, places.map(\.y).max() ?? .nan
    )
  }

  /// `lettersStandUpright()` fails if letters are upside down, or do not stand on the line.
  ///
  /// - Throws: `any Error`. If a letter is missing.
  @Test func lettersStandUpright() throws {
    let line = Typesetter().line("L", style: TextStyle(size: 100))
    let letter = try #require(line.letters.first)
    let space = extent(of: letter)
    #expect(abs(space.bottom) < 0.5)
    #expect(abs(space.top + line.capitalHeight) < 0.5)
    let foot = letter.outline.curves.filter { $0.start.y > -5 }.map(\.start.x)
    #expect((foot.max() ?? 0) - (foot.min() ?? 0) > 30)
  }

  /// `lettersFollowEachOther()` fails if letters lie on top of each other, or if the line is
  /// said to be shorter or longer than it is.
  @Test func lettersFollowEachOther() {
    let line = Typesetter().line("128 km/h", style: TextStyle(size: 50))
    let spaces = line.letters.map(extent)
    #expect(spaces.count == 7)
    for (one, next) in zip(spaces, spaces.dropFirst()) {
      #expect(next.left > one.right - 2)
    }
    #expect(abs((spaces.last?.right ?? 0) - line.width) < 5)
  }

  /// `styleDecidesTheLook()` fails if the size or the weight is not used.
  ///
  /// - Throws: `any Error`. If a letter is missing.
  @Test func styleDecidesTheLook() throws {
    let typesetter = Typesetter()
    let small = typesetter.line("I", style: TextStyle(size: 50))
    let large = typesetter.line("I", style: TextStyle(size: 100))
    #expect(abs(large.capitalHeight / small.capitalHeight - 2) < 0.02)
    var last = 0.0
    for weight in [TextStyle.Weight.regular, .medium, .semibold, .bold] {
      let line = typesetter.line("I", style: TextStyle(size: 100, weight: weight))
      let space = extent(of: try #require(line.letters.first))
      #expect(space.right - space.left > last)
      last = space.right - space.left
    }
  }

  /// `textsWithoutSizeAreEmpty(size:)` fails if Apple's standard size is used for a text that is
  /// made smaller and smaller, or whose size is missing.
  ///
  /// - Parameter size: `Double`. A size that nobody can see.
  @Test(arguments: [0, -20, .nan, .infinity, -.infinity] as [Double])
  func textsWithoutSizeAreEmpty(size: Double) {
    let line = Typesetter().line("47 km/h 🚴", style: TextStyle(size: size))
    #expect(line.letters.isEmpty && line.pictures.isEmpty)
    #expect(line.width == 0 && line.capitalHeight == 0)
  }

  /// `otherScriptsAreFound()` fails if letters that the system font lacks are left out, or if they
  /// get the shape of another letter.
  ///
  /// The Chinese sign for one is a single line across, so it is easy to recognize.
  ///
  /// - Throws: `any Error`. If a letter is missing.
  @Test func otherScriptsAreFound() throws {
    let line = Typesetter().line("Å一سرعة", style: TextStyle(size: 50))
    #expect(line.letters.count == 4)
    let sign = try #require(line.letters.map(extent).first { $0.right - $0.left > 40 })
    #expect(sign.bottom - sign.top < 10)
    #expect(sign.top < -15 && sign.bottom > -30)
  }

  /// `sameTextGivesTheSameLine()` fails if the preview and an export, which each have a typesetter,
  /// could get different letters.
  @Test func sameTextGivesTheSameLine() {
    let style = TextStyle(size: 24, weight: .semibold)
    #expect(
      Typesetter().line("8,4 m/s", style: style) == Typesetter().line("8,4 m/s", style: style))
  }

  /// `knownLettersAreReused()` fails if every number has to be prepared from the beginning, which
  /// would make each change of a speed slow.
  ///
  /// - Throws: `any Error`. If a letter is missing.
  @Test func knownLettersAreReused() throws {
    let typesetter = Typesetter()
    let style = TextStyle(size: 80)
    let first = try #require(typesetter.line("47", style: style).letters.first)
    let second = try #require(typesetter.line("14", style: style).letters.last)
    #expect(first.outline === second.outline)
  }

  /// `connectedLettersBecomeOne(_:count:)` fails if the letters of an Arabic or Hindi word are
  /// drawn one by one, or if Latin letters whose rectangles overlap can no longer be used again
  /// for other words.
  ///
  /// - Parameters:
  ///   - text: `String`. A word.
  ///   - count: `Int`. How many shapes it has.
  @Test(arguments: [("سرعة", 2), ("किमी", 1), ("AVAT", 4)])
  func connectedLettersBecomeOne(_ text: String, count: Int) {
    #expect(Typesetter().line(text, style: TextStyle(size: 60)).letters.count == count)
  }

  /// `numbersNeverJump(_:)` fails if a letter moves sideways when the digits of a number change, or
  /// if digits do not stand in the middle of their places.
  ///
  /// Apple's font for Tamil has digits of very different widths.
  ///
  /// - Parameter texts: `[String]`. The same text with different numbers.
  @Test(
    arguments: [
      ["11:11:11", "40:08:52", "77:77:77"], ["1,1 km/h", "7,4 km/h", "4,0 km/h"],
      ["السرعة 11 كم", "السرعة 47 كم"], ["௦௦௦ கி.மீ.", "௧௬௫ கி.மீ."],
    ])
  func numbersNeverJump(_ texts: [String]) {
    let typesetter = Typesetter()
    let lines = texts.map { typesetter.line($0, style: TextStyle(size: 100, weight: .bold)) }
    for line in lines {
      #expect(line.width == lines[0].width && line.letters.count == lines[0].letters.count)
      for (letter, first) in zip(line.letters, lines[0].letters) {
        let (space, other) = (extent(of: letter), extent(of: first))
        let distance = abs(space.left + space.right - other.left - other.right) / 2
        #expect(distance < (letter.outline === first.outline ? 0.001 : 9))
      }
    }
  }

  /// `everyDigitIsFound(_:isReversed:)` fails if two digits are exchanged, if one is missing, or if
  /// one gets less space than it needs.
  ///
  /// - Parameters:
  ///   - digits: `String`. The ten digits of a script, one after the other.
  ///   - isReversed: `Bool`. If the script writes numbers from right to left.
  @Test(
    arguments: [
      ("0123456789", false), ("٠١٢٣٤٥٦٧٨٩", false), ("௦௧௨௩௪௫௬௭௮௯", false), ("𞥐𞥑𞥒𞥓𞥔𞥕𞥖𞥗𞥘𞥙", true),
    ])
  func everyDigitIsFound(_ digits: String, isReversed: Bool) {
    let typesetter = Typesetter()
    let style = TextStyle(size: 50)
    let together = typesetter.line(digits, style: style)
    let single = digits.map { typesetter.line("\($0)", style: style) }
    let outlines = single.compactMap(\.letters.first?.outline)
    #expect(together.letters.map(\.outline) == (isReversed ? outlines.reversed() : outlines))
    #expect(Set(outlines).count == 10)
    #expect(together.width > 9.99 * (single.map(\.width).max() ?? 0))
  }

  /// `digitsDoNotMix()` fails if a digit has the look of another script, or of another style that
  /// was used before.
  @Test func digitsDoNotMix() {
    let typesetter = Typesetter()
    for style in [TextStyle(size: 50), TextStyle(size: 90), TextStyle(size: 50, weight: .bold)] {
      for text in ["4", "٤"] {
        #expect(typesetter.line(text, style: style) == Typesetter().line(text, style: style))
      }
    }
  }

  /// `knownWordsAreReused()` fails if letters are joined again each time the number before them
  /// changes.
  ///
  /// - Throws: `any Error`. If a word is missing.
  @Test func knownWordsAreReused() throws {
    let typesetter = Typesetter()
    let words = ["47 किमी", "118 किमी"].compactMap { text in
      typesetter.line(text, style: TextStyle(size: 33.3)).letters.last
    }
    try #require(words.count == 2)
    #expect(words[0].outline === words[1].outline)
    #expect(words[0].position != words[1].position)
  }

  /// `emojiHaveRoom(size:)` fails if an emoji is missing, or if it covers what is next to it.
  ///
  /// - Parameter size: `Double`. The size of the text. Apple makes emoji larger in small texts.
  /// - Throws: `any Error`. If a letter or an emoji is missing.
  @Test(arguments: [8.0, 20, 100]) func emojiHaveRoom(size: Double) throws {
    let line = Typesetter().line("A🚴🏔B", style: TextStyle(size: size))
    let (letters, emoji) = (line.letters.map(extent), line.pictures)
    try #require(letters.count == 2 && emoji.count == 2)
    #expect(emoji.allSatisfy { $0.size.x >= size && $0.size.y >= size })
    #expect(emoji[0].center.x - emoji[0].size.x / 2 > letters[0].right)
    #expect(emoji[1].center.x - emoji[0].center.x > size)
    #expect(emoji[1].center.x + emoji[1].size.x / 2 < letters[1].left)
  }

  /// `emojiAreNotTornApart(_:)` fails if an emoji that is made of several characters is shown as
  /// more than one picture.
  ///
  /// A couple with two colors of skin comes from the font in two halves, and both have the heart
  /// between them. It would be too strong in a text that is half transparent.
  ///
  /// - Parameter text: `String`. A single emoji.
  @Test(arguments: ["👨‍👩‍👧‍👦", "🇳🇴", "1️⃣", "❤️", "👩🏻‍❤️‍👨🏿"])
  func emojiAreNotTornApart(_ text: String) {
    let line = Typesetter().line(text, style: TextStyle(size: 50))
    #expect(line.pictures.count == 1 && line.letters.isEmpty)
  }

  /// `emojiAreReused()` fails if an emoji is drawn again when the number next to it changes, or for
  /// every size of text, or if another one is shown instead.
  ///
  /// - Throws: `any Error`. If an emoji is missing.
  @Test func emojiAreReused() throws {
    let typesetter = Typesetter()
    let small = TextStyle(size: 20)
    let lines = ["🚴 47", "🏔 47", "🏁 47", "🚴 11"].map { typesetter.line($0, style: small) }
    let large = typesetter.line("🚴 47", style: TextStyle(size: 90))
    let pictures = (lines + [large]).compactMap(\.pictures.first)
    try #require(pictures.count == 5)
    #expect(pictures[3] == pictures[0])
    #expect(pictures[4].image == pictures[0].image)
    #expect(Set(pictures.map(\.image)).count == 3)
  }
}
