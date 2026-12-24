// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

@testable import Telemetry

/// `GPMFUnpackingTests` guards that packed recordings give the same readings as if the camera had
/// not packed them.
///
/// The packed bytes were made with the packing function that GoPro has published.
@Suite struct GPMFUnpackingTests {
  /// `entry(width:_:)` holds packed readings.
  ///
  /// - Parameters:
  ///   - width: `Int`. How many bytes the camera counts together.
  ///   - packed: `[UInt8]`. The form of the readings, then the readings.
  /// - Returns: `GPMFEntry`. Starts at byte 1000 of a file.
  /// - Throws: `FileError`. If this is no entry.
  private func entry(width: Int, _ packed: [UInt8]) throws(FileError) -> GPMFEntry {
    try GPMFEntry(ByteView(.gpmf("DATA", "#", size: width, packed), position: 1000))
  }

  /// `everySignIsUnderstood()` fails if any size of a change or any length of a pause is wrong.
  @Test func everySignIsUnderstood() throws {
    let packed: [UInt8] = [
      0x73, 0x02, 0x01, 0x4C, 0x00, 0x00, 0x00, 0x01, 0x97, 0x19, 0xDB, 0x7E, 0xBB, 0xD1, 0xA7,
      0x56, 0xBF, 0x9F, 0x78, 0x38, 0x79, 0xB9, 0xFC, 0x3C, 0x7C, 0xBC, 0xFD, 0xBD, 0xF9, 0x1C,
      0x9E, 0x57, 0x2F, 0xD1, 0xE9, 0xE2, 0xB8, 0xBE, 0x33, 0x8D, 0xF5, 0x3D, 0x5E, 0x21, 0xC4,
      0x78, 0xE7, 0x1D, 0xF5, 0x9E, 0xB7, 0xFC, 0x7F, 0x9E, 0x24, 0xE2, 0x5E, 0x3E, 0xE3, 0xFF,
      0x5C, 0xF5, 0xDE, 0x27, 0x71, 0x3F, 0x8F, 0x5C, 0x7B, 0xF5, 0xF7, 0xAF, 0xF8, 0x9A, 0xE2,
      0x6F, 0x8F, 0x2E, 0x3C, 0xFD, 0x7A, 0xF5, 0xEF, 0x89, 0x87, 0x13, 0x1E, 0x3C, 0x1C, 0x78,
      0x7D, 0x78, 0x7A, 0xF1, 0xF5, 0xE5, 0xEB, 0xCF, 0x89, 0x93, 0x89, 0x97, 0x89, 0x9B, 0x89,
      0x9F, 0x8F, 0x1B, 0x8F, 0x1F, 0xF4, 0xFE, 0x9F, 0xF9, 0xFE, 0xCE, 0x3C, 0x41, 0x38, 0x8E,
      0x3C, 0x4F, 0xFD, 0x9E, 0x3C, 0x50, 0x00, 0x00,
    ]
    var expected: [Double] = [0] + (1...38).flatMap { [Double($0), 0] }
    for (value, length) in zip([0.0, 1, 2, 3], [16, 32, 64, 128]) {
      expected += [Double](repeating: value, count: length) + [value + 1]
    }
    expected += [5004, 4965] + [Double](repeating: 4965, count: 9)
    let unpacked = try entry(width: 2, packed).unpacked()
    #expect(unpacked.key == "DATA" && unpacked.type == .int16)
    #expect(unpacked.size == 2 && unpacked.count == 332)
    #expect(try unpacked.numbers() == expected)
  }

  /// `coarseBytesAreUnpacked()` fails if several axes are mixed up, or if changes that were counted
  /// in steps of two become too small.
  @Test func coarseBytesAreUnpacked() throws {
    let packed: [UInt8] = [
      0x62, 0x02, 0x00, 0x3C, 0x78, 0x00, 0x02, 0x00, 0x71, 0xE2, 0x44, 0x1C, 0x78, 0x8E, 0xE5,
      0xE3, 0xC5, 0x00, 0x02, 0x00, 0x8E, 0x3C, 0x42, 0x78, 0x71, 0xE2, 0x4D, 0xF1, 0xE2, 0x1E,
      0x71, 0xE2, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    ]
    let unpacked = try entry(width: 1, packed).unpacked()
    let columns = try GPMFLayout(of: unpacked, describedBy: nil).columns(of: unpacked)
    let rest = [Double](repeating: 116, count: 51)
    #expect(columns.count == 2 && unpacked.type == .int8)
    #expect(columns.first == [120, 120, -120, -120, -120, 118, 118, 118, 116] + rest)
    #expect(columns.last?.prefix(10) == [0, 2, 2, 80, 82, 82, 82, -120, 0, 0])
  }

  /// `largeNumbersAreUnpacked()` fails if the two halves of a large number do not change at the
  /// same time.
  ///
  /// GoPro packs them separately.
  @Test func largeNumbersAreUnpacked() throws {
    let packed: [UInt8] = [
      0x6C, 0x08, 0x00, 0x14, 0x23, 0xB5, 0xB5, 0xC7, 0xFF, 0xFF, 0xFF, 0xFF, 0x00, 0x01, 0x21,
      0xC7, 0x89, 0x71, 0x27, 0xC7, 0x8A, 0x00, 0x00, 0x01, 0x8E, 0x3C, 0x44, 0xDF, 0x78, 0xE3,
      0xC4, 0xF8, 0x80, 0xE3, 0xC5, 0x00, 0x00, 0x01, 0x84, 0x66, 0xF1, 0xE2, 0x80, 0x00, 0x00,
      0x01, 0x93, 0x30, 0xBC, 0x78, 0xA0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    ]
    let unpacked = try entry(width: 2, packed).unpacked()
    let columns = try GPMFLayout(of: unpacked, describedBy: nil).columns(of: unpacked)
    let latitudes: [Double] = [
      599_111_111, 599_111_112, 599_111_112, 599_131_071, 599_131_072, 599_131_072,
    ]
    let small: [Double] = [-1, 0, 1, 65_535, 65_536, 65_536, -65_536, -65_537]
    #expect(columns.first == latitudes + [Double](repeating: -599_131_072, count: 14))
    #expect(columns.last == small + [Double](repeating: -65_537, count: 12))
  }

  /// `otherEntriesStayTheSame()` fails if the app tries to unpack what was never packed.
  @Test func otherEntriesStayTheSame() throws {
    let entry = try GPMFEntry(ByteView(.gpmf("ACCL", "s", axes: 3, [Int16](1...6))))
    #expect(try entry.unpacked().numbers() == [1, 2, 3, 4, 5, 6])
  }

  /// `damageIsReported(_:_:)` fails if damaged packing gives wrong readings without a word, or if
  /// it crashes the app.
  ///
  /// The sign `1110001111000101` ends an axis. In hexadecimal digits, it is `E3C5`.
  ///
  /// - Parameters:
  ///   - what: `String`. What is wrong. Shown if the test fails.
  ///   - packed: `[UInt8]`. The damaged packing.
  /// - Throws: An error if this is no entry.
  @Test(
    arguments: [
      ("nothing at all", []), ("no first reading", [0x73, 2, 0, 9, 0]),
      ("no axis", [0x73, 2, 0, 9, 0, 1]), ("no end", [0x73, 2, 0, 9, 0, 1, 0, 1, 0, 0]),
      ("end is cut off", [0x73, 2, 0, 9, 0, 1, 0, 1, 0x0E, 0x3C]),
      ("too many readings", [0x73, 2, 0, 9, 0, 1, 0, 1, 0, 0, 0xE3, 0xC5]),
      ("one reading too many", [0x73, 2, 0, 2, 0, 1, 0, 1, 0x8E, 0x3C, 0x50, 0]),
      ("a long pause", [0x73, 2, 0, 9, 0, 1, 0, 1, 0xFF, 0x5C, 0x78, 0xA0]),
      ("large change is cut off", [0x73, 2, 0, 9, 0, 1, 0, 1, 0xE3, 0xC4]),
      ("second axis is missing", [0x73, 4, 0, 9, 0, 1, 0, 2, 0, 1, 0xE3, 0xC5]),
      ("no readings", [0x73, 2, 0, 0, 0, 1, 0, 1, 0xE3, 0xC5]),
      ("no size", [0x73, 0, 0, 9, 0, 1, 0xE3, 0xC5]),
      (
        "three bytes in a reading",
        [0x62, 3, 0, 2, 1, 2, 3, 1, 0xE3, 0xC5, 1, 0, 0xE3, 0xC5, 1, 0, 0xE3, 0xC5]
      ),
      ("two bytes in a reading of one", [0x73, 1, 0, 9, 1, 0, 1, 0, 0xE3, 0xC5]),
      (
        "a few bytes for millions of values",
        [0x62, 254, 0xFF, 0xFF] + [UInt8](repeating: 0, count: 254)
          + [[UInt8]](repeating: [0, 1, 0xE3, 0xC5], count: 254).joined()
      ),
      ("packed twice", [0x23, 1, 0, 9, 1, 1, 0xE3, 0xC5]),
      ("entries", [0x00, 1, 0, 9, 1, 1, 0xE3, 0xC5]),
      ("unknown letter", [0x78, 1, 0, 9, 1, 1, 0xE3, 0xC5]),
      (
        "very long values",
        [0x64, 8, 0, 9] + [UInt8](repeating: 0, count: 8)
          + [0, 1, 0xE3, 0xC5, 0, 1, 0xE3, 0xC5, 0, 1, 0xE3, 0xC5, 0, 1, 0xE3, 0xC5]
      ),
    ] as [(String, [UInt8])])
  func damageIsReported(_ what: String, _ packed: [UInt8]) throws {
    let entry = try entry(width: 1, packed)
    let error = #expect(throws: FileError.self, "\(what)") { try entry.unpacked() }
    guard case .damaged(let position) = try #require(error) else {
      Issue.record("another error for \(what)")
      return
    }
    #expect((1008...1008 + packed.count).contains(position))
  }

  /// `shortestPackingIsRead(_:expected:)` fails if an axis that never changes is refused.
  ///
  /// It consists only of the sign for its end.
  ///
  /// - Parameters:
  ///   - packed: `[UInt8]`. The form of the readings, the first one, and the end of each axis.
  ///   - expected: `[Double]`. All readings.
  /// - Throws: `FileError`. If they cannot be unpacked.
  @Test(
    arguments: [
      ([0x73, 4, 0, 3, 0, 1, 0, 2, 0, 1, 0xE3, 0xC5, 0, 1, 0xE3, 0xC5], [1, 2, 1, 2, 1, 2]),
      ([0x42, 1, 0, 5, 200, 1, 0xE3, 0xC5], [200, 200, 200, 200, 200]),
      ([0x73, 2, 0, 1, 0, 9, 0, 1, 0xE3, 0xC5], [9]),
    ] as [([UInt8], [Double])])
  func shortestPackingIsRead(_ packed: [UInt8], expected: [Double]) throws {
    let unpacked = try entry(width: 1, packed).unpacked()
    #expect(try unpacked.numbers() == expected)
    #expect(unpacked.content.position == 1008)
  }
}
