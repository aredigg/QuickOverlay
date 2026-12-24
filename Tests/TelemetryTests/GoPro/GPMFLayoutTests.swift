// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

@testable import Telemetry

/// `GPMFLayoutTests` guards that readings with several values are divided correctly, also if the
/// values are of different kinds.
@Suite struct GPMFLayoutTests {
  /// `columns(of:_:)` divides readings into their values.
  ///
  /// - Parameters:
  ///   - data: `[UInt8]`. An entry with the readings.
  ///   - description: `String?`. The kinds of the values. `nil` if there is no such entry.
  /// - Returns: `[[Double]]`. All first values, then all second ones, and so on.
  /// - Throws: `FileError`. If the description does not fit.
  private func columns(of data: [UInt8], _ description: String?) throws(FileError) -> [[Double]] {
    let entry = try GPMFEntry(ByteView(data, position: 500))
    let bytes = description.map { [UInt8].gpmf("TYPE", $0) }
    let described = try bytes.map { (bytes) throws(FileError) in
      try GPMFEntry(ByteView(bytes, position: 100))
    }
    let layout = try GPMFLayout(of: entry, describedBy: described)
    return try layout.columns(of: entry)
  }

  /// `everyAxisIsFound()` fails if the axes of a sensor are mixed up.
  @Test func everyAxisIsFound() throws {
    let motion: [UInt8] = .gpmf("ACCL", "s", axes: 3, [Int16]([1, -2, 3, 4, -5, 6]))
    #expect(try columns(of: motion, nil) == [[1, 4], [-2, -5], [3, 6]])
    #expect(try columns(of: motion, "SSS") == [[1, 4], [-2, -5], [3, 6]])
    let nothing: [UInt8] = .gpmf("ACCL", "s", size: 6, [])
    #expect(try columns(of: nothing, nil) == [[], [], []])
  }

  /// `structuresAreDivided(_:_:expected:)` fails if a value is read from a wrong place or as a
  /// wrong kind.
  ///
  /// - Parameters:
  ///   - description: `String`. The kinds of the values, as GoPro writes them.
  ///   - bytes: `[UInt8]`. Two readings.
  ///   - expected: `[[Double]]`. The values of both.
  /// - Throws: `FileError`. If the description does not fit.
  @Test(
    arguments: [
      (
        "Lfb", [0, 0, 0, 7, 0x3F, 0x80, 0, 0, 0xFF, 0, 0, 0, 8, 0xBF, 0, 0, 0, 2],
        [[7, 8], [1, -0.5], [-1, 2]]
      ),
      ("S[2]B\0\0", [0, 1, 0, 2, 3, 1, 0, 2, 0, 4], [[1, 256], [2, 512], [3, 4]]),
      ("B[1]B[3]", [1, 2, 3, 4, 5, 6, 7, 8], [[1, 5], [2, 6], [3, 7], [4, 8]]),
      (
        "Fd",
        Array("SNOW".utf8) + .number((0.25).bitPattern) + Array("BEAC".utf8)
          + .number((-3.5).bitPattern), [[1_397_641_047, 1_111_834_947], [0.25, -3.5]]
      ),
    ] as [(String, [UInt8], [[Double]])])
  func structuresAreDivided(_ description: String, _ bytes: [UInt8], expected: [[Double]]) throws {
    let data: [UInt8] = .gpmf("DATA", "?", size: bytes.count / 2, bytes)
    #expect(try columns(of: data, description) == expected)
  }

  /// `otherMembersDoNotDisturb()` fails if a date or a text makes the numbers beside it unusable.
  @Test func otherMembersDoNotDisturb() throws {
    let bytes = [1] + [UInt8](repeating: 9, count: 33) + [2]
    let columns = try columns(of: .gpmf("DATA", "?", size: 35, bytes), "BUGuB")
    #expect(columns.count == 5 && columns.allSatisfy { $0.count == 1 })
    #expect(columns.first == [1] && columns.last == [2])
    #expect(columns[1...3].allSatisfy { $0[0].isNaN })
  }

  /// `wrongDescriptionsAreRefused(_:)` fails if a description that does not fit gives wrong values,
  /// crashes the app, or fills its memory.
  ///
  /// - Parameter description: `String`. Does not fit to readings of 8 bytes.
  @Test(arguments: [
    "", "f", "fff", "fx", "fff[", "f[", "f[]", "f[0]", "f[-2]", "f[+2]", "f[2", "f2]", "[2]f",
    "f[0]ff", "f[1][2]", "f[99999999999999999999]", "d[2305843009213693953]", "f[2]\0f",
    "B[9999999]", "?[2]", "#[8]", "\0[8]", "f f",
  ])
  func wrongDescriptionsAreRefused(_ description: String) {
    let data: [UInt8] = .gpmf("DATA", "?", size: 8, [UInt8](repeating: 1, count: 16))
    #expect(throws: FileError.damaged(position: 108)) { try columns(of: data, description) }
  }

  /// `readingsWithoutLayoutAreRefused(_:size:)` fails if the app invents a layout.
  ///
  /// - Parameters:
  ///   - type: `Unicode.Scalar`. The letter for the kind of the values.
  ///   - size: `Int`. How many bytes each reading has.
  @Test(
    arguments: [("?", 8), ("x", 8), ("\0", 8), ("#", 8), ("s", 0), ("s", 3), ("d", 4)]
      as [(Unicode.Scalar, Int)])
  func readingsWithoutLayoutAreRefused(_ type: Unicode.Scalar, size: Int) {
    let data: [UInt8] = .gpmfHeader("DATA", type, size: size, count: 1) + [UInt8](1...8)
    #expect(throws: FileError.damaged(position: 508)) { try columns(of: data, nil) }
  }
}
