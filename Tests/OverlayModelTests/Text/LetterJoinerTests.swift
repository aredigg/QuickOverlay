// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import OverlayModel

/// `LetterJoinerTests` guards which letters are drawn as one shape.
@Suite struct LetterJoinerTests {
  /// `touchingLettersAreJoined(letters:shapes:)` fails if letters that overlap or touch stay apart,
  /// if a letter that connects two others loses one of them, or if letters are joined that only
  /// stand close together.
  ///
  /// - Parameters:
  ///   - letters: `[ClosedRange<Double>]`. Where each letter begins and ends.
  ///   - shapes: `[ClosedRange<Double>]`. The same for the shapes that remain.
  @Test(
    arguments: [
      ([3...10, 9...20], [3...20]), ([3...10, 10.001...20], [3...20]),
      ([3...10, 10.1...20], [3...10, 10.1...20]), ([3...10, 20...30, 5...25], [3...30]),
    ] as [([ClosedRange<Double>], [ClosedRange<Double>])])
  func touchingLettersAreJoined(
    letters: [ClosedRange<Double>], shapes: [ClosedRange<Double>]
  ) {
    var joiner = LetterJoiner()
    let joined = joiner.joined(
      letters.map { range in
        let width = range.upperBound - range.lowerBound
        let outline = Outline(corners: [[[0, 0], [width, 0], [width, 10], [0, 10]]])
        return TextLine.Letter(outline: outline, position: [range.lowerBound, 0])
      })
    #expect(joined.count == shapes.count)
    for (letter, shape) in zip(joined, shapes) {
      #expect(abs(letter.position.x + letter.outline.topLeft.x - shape.lowerBound) < 0.002)
      #expect(abs(letter.position.x + letter.outline.bottomRight.x - shape.upperBound) < 0.002)
    }
  }
}
