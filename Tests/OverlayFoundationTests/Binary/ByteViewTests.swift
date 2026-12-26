// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Testing

/// `ByteViewTests` guards that no length or position from a damaged file can crash the app.
@Suite struct ByteViewTests {
  /// `view` holds the bytes from 0 to 15, at position 1000 of a file.
  ///
  /// `ByteView`. Each byte tells its own place.
  private let view = ByteView(Array(0..<16), position: 1000)

  /// `numbersHaveTheRightOrder()` fails if the bytes of a number are exchanged, or if a number can
  /// only start at certain places.
  @Test func numbersHaveTheRightOrder() throws {
    #expect(try view.number(at: 1, as: UInt8.self) == 1)
    #expect(try view.number(at: 1, as: UInt16.self) == 0x0102)
    #expect(try view.number(at: 3, as: UInt32.self) == 0x0304_0506)
    #expect(try view.number(at: 5, as: UInt64.self) == 0x0506_0708_090A_0B0C)
    #expect(try view.number(at: 3, as: UInt32.self, .littleEndian) == 0x0605_0403)
    #expect(try ByteView([0xFF, 0xFE]).number(at: 0, as: Int16.self) == -2)
  }

  /// `rowsOfNumbersAreTheSameAsSingleOnes()` fails if a row is moved, or read in the wrong order.
  @Test func rowsOfNumbersAreTheSameAsSingleOnes() throws {
    #expect(try view.numbers(at: 1, count: 3, as: UInt16.self) == [0x0102, 0x0304, 0x0506])
    #expect(try view.numbers(at: 1, count: 2, as: Int16.self, .littleEndian) == [0x0201, 0x0403])
    #expect(try view.numbers(at: 16, count: 0, as: UInt64.self) == [])
  }

  /// `partsKnowWhereTheyAre()` fails if a part of a part starts in the wrong place, or if a message
  /// about it would name the wrong byte of the file.
  @Test func partsKnowWhereTheyAre() throws {
    let part = try view.part(at: 4, count: 8).part(at: 2, count: 3)
    #expect(part.count == 3 && part.position == 1006)
    #expect(try part.numbers(at: 0, count: 3, as: UInt8.self) == [6, 7, 8])
    #expect(try view.rest(from: 14).numbers(at: 0, count: 2, as: UInt8.self) == [14, 15])
    #expect(throws: FileError.damaged(position: 1009)) { try part.number(at: 3, as: UInt8.self) }
  }

  /// `everyContentHasItsOwnFingerprint()` fails if a part of a file has another fingerprint than
  /// the same bytes at another place, or if a changed byte is not noticed.
  ///
  /// The first value is the example in the definition of SHA-256. Other versions of the app must
  /// calculate the same ones, because they are saved in projects.
  @Test func everyContentHasItsOwnFingerprint() throws {
    let text = ByteView(Array("--abc--".utf8), position: 5)
    let digits = try text.part(at: 2, count: 3).fingerprint.map { String($0, radix: 16) }
    #expect(digits.prefix(4) == ["ba", "78", "16", "bf"] && digits.count == 32)
    #expect(try text.part(at: 2, count: 3).fingerprint == ByteView(Array("abc".utf8)).fingerprint)
    #expect(try text.part(at: 2, count: 3).fingerprint != text.part(at: 2, count: 4).fingerprint)
    #expect(ByteView(Array("abd".utf8)).fingerprint != ByteView(Array("abc".utf8)).fingerprint)
  }

  /// `placesOutsideAreRefused(_:)` fails if anything outside can be read, although it is still in
  /// memory, or if an extreme length crashes the app.
  ///
  /// - Parameter place: `(offset: Int, count: Int)`. Where something of two bytes each would be.
  ///   The part that is asked has twelve bytes, with others before and after it.
  /// - Throws: An error from the test library if the part cannot be created.
  @Test(arguments: [
    (11, 1), (12, 1), (13, 0), (-1, 1), (-2, 1), (0, 7), (0, -1), (12, -1), (4, .max), (4, .min),
    (.max, 1), (.min, 1), (.max, .max), (.min, .min), (0, .max / 2 + 1),
  ])
  func placesOutsideAreRefused(_ place: (offset: Int, count: Int)) throws {
    let part = try view.part(at: 2, count: 12)
    #expect(throws: FileError.self) {
      try part.numbers(at: place.offset, count: place.count, as: UInt16.self)
    }
    let (double, isTooLarge) = place.count.multipliedReportingOverflow(by: 2)
    #expect(throws: FileError.self) {
      try part.part(at: place.offset, count: isTooLarge ? place.count : double)
    }
    if place.count == 1 {
      #expect(throws: FileError.self) { try part.number(at: place.offset, as: UInt16.self) }
    }
  }

  /// `placesOutsideCannotBeTheStart(_:)` fails if the rest of a part can begin outside of it.
  ///
  /// - Parameter offset: `Int`. A place that is not in a part of 16 bytes, and not at its end.
  @Test(arguments: [-1, 17, .max, .min])
  func placesOutsideCannotBeTheStart(_ offset: Int) {
    #expect(throws: FileError.self) { try view.rest(from: offset) }
    #expect(throws: Never.self) { try view.rest(from: 16) }
  }

  /// `damageIsShownInsideTheFile(_:_:)` fails if a message names a byte that cannot exist.
  ///
  /// - Parameters:
  ///   - offset: `Int`. Where a damaged file says that a number is.
  ///   - position: `Int`. The byte that the message must name.
  @Test(arguments: [(15, 1015), (99, 1016), (.max, 1016), (-5, 1000), (.min, 1000)])
  func damageIsShownInsideTheFile(_ offset: Int, _ position: Int) {
    #expect(throws: FileError.damaged(position: position)) {
      try view.number(at: offset, as: UInt32.self)
    }
  }
}
