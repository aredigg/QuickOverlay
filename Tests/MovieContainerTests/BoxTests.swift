// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

@testable import MovieContainer

/// `BoxTests` guards that the content of an index is divided in the right places.
@Suite struct BoxTests {
  /// `boxes(in:)` reads boxes at position 100 of a file.
  ///
  /// - Parameter bytes: `[UInt8]`. The content that holds the boxes.
  /// - Returns: `(boxes: [Box], problems: [FileError])`. What was found, and what was wrong.
  private func boxes(in bytes: [UInt8]) -> (boxes: [Box], problems: [FileError]) {
    var problems: [FileError] = []
    let boxes = ByteView(bytes, position: 100).boxes(noting: &problems)
    return (boxes, problems)
  }

  /// `memoryIsNotFilledByBoxes()` fails if a damaged file can fill the memory with empty boxes.
  @Test func memoryIsNotFilledByBoxes() {
    let box: [UInt8] = .box("free")
    let (boxes, problems) = boxes(in: [UInt8](repeatElement(box, count: 10_005).joined()))
    #expect(boxes.count == 10_000)
    #expect(problems.count == 1)
  }

  /// `everyBoxIsFound()` fails if a box is skipped, or if its content starts or ends in the wrong
  /// place.
  @Test func everyBoxIsFound() throws {
    let bytes: [UInt8] =
      .box("tkhd", [1, 2, 3]) + .box("free") + .longHeader("mdia", length: 18) + [4, 5]
      + .box("udta", .box("name", [6])) + .header("wide", length: 0) + [7, 8]
    let (boxes, problems) = boxes(in: bytes)
    #expect(problems == [])
    #expect(boxes.map(\.type) == ["tkhd", "free", "mdia", "udta", "wide"])
    #expect(boxes.map(\.content.position) == [108, 119, 135, 145, 162])
    #expect(boxes.map(\.content.count) == [3, 0, 2, 9, 2])
    #expect(try boxes[2].content.number(at: 0, as: UInt16.self) == 0x0405)
  }

  /// `endsWithoutBoxesAreHarmless(_:)` fails if a correct file is called damaged because of the
  /// zeros that QuickTime writes after the last box, or because of a box that fills the rest.
  ///
  /// - Parameter end: `[UInt8]`. What follows after the last ordinary box.
  @Test(
    arguments: [
      [], [0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], .header("free", length: 0) + [1],
    ] as [[UInt8]])
  func endsWithoutBoxesAreHarmless(_ end: [UInt8]) {
    let (boxes, problems) = boxes(in: .box("name", [1]) + end)
    #expect(problems == [])
    #expect(boxes.first?.type == "name" && boxes.count == (end.count > 8 ? 2 : 1))
  }

  /// `wrongLengthsStopTheReading(_:)` fails if a wrong length crashes the app, never ends, or takes
  /// away the boxes before it.
  ///
  /// - Parameter header: `[UInt8]`. The start of a box with an impossible length.
  @Test(
    arguments: [
      .header("mdia", length: 2), .header("mdia", length: 7), .header("mdia", length: 9),
      .header("mdia", length: .max), .header("mdia", length: 1),
      .header("mdia", length: 1) + [0, 0, 0, 0], .longHeader("mdia", length: 0),
      .longHeader("mdia", length: 15), .longHeader("mdia", length: 17),
      .longHeader("mdia", length: UInt64(Int.max)),
      .longHeader("mdia", length: UInt64(Int.max) + 1),
      .longHeader("mdia", length: .max),
    ] as [[UInt8]])
  func wrongLengthsStopTheReading(_ header: [UInt8]) {
    let (boxes, problems) = boxes(in: .box("tkhd", [1, 2]) + header)
    #expect(boxes.map(\.type) == ["tkhd"])
    #expect(problems.count == 1)
  }
}
