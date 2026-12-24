// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

@testable import Telemetry

/// `GPMFEntryTests` guards that everything a GoPro has written is read correctly, and that damaged
/// telemetry cannot crash the app.
@Suite struct GPMFEntryTests {
  /// `entries(in:)` reads some entries that have no faults.
  ///
  /// - Parameter bytes: `[UInt8]`. The entries as in a file.
  /// - Returns: `[GPMFEntry]`. All of them.
  private func entries(in bytes: [UInt8]) -> [GPMFEntry] {
    var problems: [FileError] = []
    let entries = ByteView(bytes).entries(noting: &problems)
    #expect(problems == [])
    return entries
  }

  /// `everyNumberIsRead(_:_:_:)` fails if a value has the wrong size, the wrong sign, or its bytes
  /// in the wrong order.
  ///
  /// - Parameters:
  ///   - type: `Unicode.Scalar`. The letter that GoPro uses for this type.
  ///   - bytes: `[UInt8]`. Two numbers.
  ///   - expected: `[Double]`. The same numbers.
  /// - Throws: `FileError`. If they cannot be read.
  @Test(
    arguments: [
      ("b", [0x7F, 0x80], [127, -128]), ("B", [0x7F, 0x80], [127, 128]),
      ("s", [0x01, 0x02, 0xFF, 0xFE], [258, -2]), ("S", [0x01, 0x02, 0xFF, 0xFE], [258, 65_534]),
      ("l", [0, 1, 0, 2, 0xFF, 0xFF, 0xFF, 0xFE], [65_538, -2]),
      ("L", [0, 1, 0, 2, 0xFF, 0xFF, 0xFF, 0xFE], [65_538, 4_294_967_294]),
      ("j", .number(Int64(1) << 40) + .number(Int64(-2)), [1_099_511_627_776, -2]),
      ("J", .number(UInt64(1) << 40) + .number(UInt64(1) << 63), [1_099_511_627_776, 0x1p63]),
      ("f", [0x41, 0xCC, 0, 0, 0xBF, 0x80, 0, 0], [25.5, -1]),
      ("d", .number((25.5).bitPattern) + .number((-1e300).bitPattern), [25.5, -1e300]),
      ("q", [0, 25, 0x80, 0, 0xFF, 0xFF, 0x40, 0], [25.5, -0.75]),
      ("Q", .number(Int64(51) << 31) + .number(Int64(-3) << 30), [25.5, -0.75]),
      ("c", [0x41, 0xB5], [65, 181]),
      ("F", Array("SNOWBEAC".utf8), [1_397_641_047, 1_111_834_947]),
    ] as [(Unicode.Scalar, [UInt8], [Double])])
  func everyNumberIsRead(_ type: Unicode.Scalar, _ bytes: [UInt8], _ expected: [Double]) throws {
    let pairs = try #require(entries(in: .gpmf("DATA", type, size: bytes.count, bytes)).first)
    #expect(try pairs.numbers() == expected)
    #expect(pairs.size == bytes.count && pairs.count == 1)
    let single = try #require(entries(in: .gpmf("DATA", type, size: bytes.count / 2, bytes)).first)
    #expect(try single.numbers() == expected)
    #expect(single.size == bytes.count / 2 && single.count == 2)
  }

  /// `entriesInEntriesAreFound()` fails if a sensor is lost, or if an entry starts at a wrong place
  /// because of the zeros between them.
  @Test func entriesInEntriesAreFound() throws {
    let sensor: [UInt8] = .gpmf(
      "STRM", holding: .gpmf("STNM", "Light"), .gpmf("SHUT", "s", axes: 3, [Int16](1...6)))
    let camera: [UInt8] = .gpmf("DEVC", holding: .gpmf("DVNM", "Camera"), sensor, sensor)
    let zeros: [UInt8] = [0, 0, 0, 0]
    let devices = entries(in: camera + zeros + camera + zeros + zeros + zeros)
    #expect(devices.map(\.key) == ["DEVC", "DEVC"] && devices.map(\.type) == [.entries, .entries])
    var problems: [FileError] = []
    let parts = try #require(devices.last).content.entries(noting: &problems)
    #expect(parts.map(\.key) == ["DVNM", "STRM", "STRM"])
    let values = try #require(parts.last).content.entries(noting: &problems)
    #expect(values.map(\.key) == ["STNM", "SHUT"])
    #expect(try values.last?.numbers() == [1, 2, 3, 4, 5, 6])
    #expect(values.last?.content.position == 2 * camera.count + 4 - 12)
    #expect(problems == [])
  }

  /// `everyNameIsAllowed()` fails if values are lost because of their name.
  ///
  /// GoPro uses capital letters and digits. Others can use small letters, and short names end with
  /// spaces.
  @Test func everyNameIsAllowed() {
    let names: [FourCharacterCode] = ["GPS5", "AZaz", "az09", "F 1 ", "   A"]
    let bytes = names.flatMap { [UInt8].gpmf($0, "S", [UInt16(1), 2]) }
    #expect(entries(in: bytes).map(\.key) == names)
  }

  /// `everyTextIsRead(_:text:texts:)` fails if the name of a sensor or its unit is not shown as the
  /// camera means it.
  ///
  /// - Parameters:
  ///   - bytes: `[UInt8]`. One entry.
  ///   - text: `String?`. All of it as one text. `nil` if this makes no sense for its type.
  ///   - texts: `[String]?`. One text for each group of bytes. `nil` if this makes no sense.
  /// - Throws: An error if there is no entry.
  @Test(
    arguments: [
      (.gpmf("STNM", "c", size: 6, Array("Camera".utf8)), "Camera", ["Camera"]),
      (.gpmf("STNM", "Eye\0"), "Eye", ["E", "y", "e", ""]),
      (.gpmf("SIUN", "c", size: 4, [0x6D, 0x2F, 0x73, 0xB2]), "m/s²", ["m/s²"]),
      (
        .gpmf("UNIT", "c", size: 3, Array("degm\0\0m/s".utf8)), "degm\0\0m/s", ["deg", "m", "m/s"]
      ),
      (.gpmf("RMRK", "u", size: 1, Array("Å på".utf8)), "Å på", nil),
      (.gpmf("GPSA", "F", size: 4, Array("MSLVWGS8".utf8)), "MSLVWGS8", ["MSLV", "WGS8"]),
      (
        .gpmf("UUID", "G", size: 16, [UInt8](0xA0...0xAF)), nil,
        ["A0A1A2A3-A4A5-A6A7-A8A9-AAABACADAEAF"]
      ),
      (.gpmf("STNM", "c", size: 1, []), "", []),
    ] as [([UInt8], String?, [String]?)])
  func everyTextIsRead(_ bytes: [UInt8], text: String?, texts: [String]?) throws {
    let entry = try #require(entries(in: bytes).first)
    if let text { #expect(entry.text == text) }
    if let texts { #expect(entry.texts == texts) }
  }

  /// `satelliteTimeIsRead(_:nanoseconds:)` fails if the date of a recording is wrong, or if a
  /// camera without reception gets a date.
  ///
  /// - Parameters:
  ///   - text: `String`. The date as a GoPro writes it.
  ///   - nanoseconds: `Int64?`. The same time, counted from 1970. `nil` if there is no such time.
  /// - Throws: An error if there is no entry.
  @Test(
    arguments: [
      ("260724140312.045", 1_784_901_792_045_000_000),
      ("000101000000.000", 946_684_800_000_000_000),
      ("240229235959.999", 1_709_251_199_999_000_000), ("000000000000.000", nil),
      ("230229000000.000", nil), ("10101000000.0000", nil), ("1260724140312.045", nil),
      ("260724140312", nil), ("260724140312.0450", nil), ("260724140312.045.1", nil),
      ("2607241403xx.045", nil), ("-60724140312.045", nil), ("260724140312.-45", nil),
      ("+60724140312.045", nil), ("260724140312.+45", nil), ("", nil),
    ] as [(String, Int64?)])
  func satelliteTimeIsRead(_ text: String, nanoseconds: Int64?) throws {
    let entry = try #require(
      entries(
        in: .gpmf("GPSU", "U", size: max(1, text.utf8.count), Array(text.utf8))
      ).first)
    #expect(entry.date == nanoseconds.map { ClockTime(nanoseconds: $0) })
  }

  /// `oddNamesHideNothing(_:)` fails if everything after an entry is lost, only because its name
  /// has a character that should not be there.
  ///
  /// - Parameter after: `[UInt8]`. What follows after the entry with the odd name.
  @Test(arguments: [.gpmf("GPS5", "S", [UInt16(1), 2]), []] as [[UInt8]])
  func oddNamesHideNothing(_ after: [UInt8]) {
    let bytes = .gpmf("TSMP", "L", [UInt32(1)]) + .gpmf("L\u{1}GS", "S", [UInt16(3), 4]) + after
    var problems: [FileError] = []
    let entries = ByteView(bytes, position: 1000).entries(noting: &problems)
    #expect(entries.map(\.key) == (after.isEmpty ? ["TSMP"] : ["TSMP", "GPS5"]))
    #expect(problems == [.damaged(position: 1012)])
  }

  /// `damageDoesNotSpread(_:position:)` fails if what was recorded before a damaged place is lost,
  /// if the damage is not mentioned, or if the app crashes.
  ///
  /// - Parameters:
  ///   - bytes: `[UInt8]`. What follows after an entry without faults.
  ///   - position: `Int`. Where the damage is, counted from the start of these bytes.
  @Test(
    arguments: [
      (.gpmfHeader("ACCL", "s", size: 6, count: 1), 8),
      (.gpmfHeader("ACCL", "s", size: 255, count: 65_535) + [1, 2, 3, 4], 8),
      (.gpmfHeader("STRM", "\0", size: 4, count: 3) + [UInt8](repeating: 0, count: 8), 8),
      (.gpmf("AC\u{1}L", "s", [Int16(1), 2]), 0), (.gpmf("AC_L", "s", [Int16(1), 2]), 0),
      (.gpmf("AC_L", "s", [Int16(1), 2]) + [1, 2, 3, 4] + .gpmf("GPS5", "s", [Int16(1), 2]), 0),
      ([0, 0, 0, 0] + .gpmfHeader("ACCL", "s", size: 6, count: 1), 12),
    ] as [([UInt8], Int)])
  func damageDoesNotSpread(_ bytes: [UInt8], position: Int) {
    let good: [UInt8] = .gpmf("TSMP", "L", [UInt32(1)])
    var problems: [FileError] = []
    let entries = ByteView(good + bytes, position: 1000).entries(noting: &problems)
    #expect(entries.map(\.key) == ["TSMP"])
    #expect(problems == [.damaged(position: 1000 + good.count + position)])
  }

  /// `cutOffPaddingIsHarmless()` fails if the last entry is lost because the zeros after it are
  /// missing, or because there is something left that is too short for an entry.
  @Test func cutOffPaddingIsHarmless() {
    #expect(entries(in: .gpmf("STNM", "Light").dropLast(3)).map(\.text) == ["Light"])
    #expect(entries(in: .gpmf("STNM", "Eyes") + [1, 2, 3, 4, 5, 6, 7]).map(\.text) == ["Eyes"])
  }

  /// `otherValuesAreNoNumbers(_:_:)` fails if the app takes a text for a measurement, or if it
  /// crashes because of an unknown type or an impossible size.
  ///
  /// - Parameters:
  ///   - type: `Unicode.Scalar`. A letter, also one that GoPro does not use.
  ///   - size: `Int`. How many bytes each reading should have.
  /// - Throws: An error if there is no entry.
  @Test(
    arguments: [
      ("\0", 4), ("?", 4), ("#", 1), ("u", 1), ("U", 16), ("G", 16), ("G", 6), ("x", 4), ("s", 3),
      ("l", 2), ("\u{FF}", 8), ("f", 0), ("s", 0),
    ] as [(Unicode.Scalar, Int)])
  func otherValuesAreNoNumbers(_ type: Unicode.Scalar, _ size: Int) throws {
    let bytes: [UInt8] =
      .gpmfHeader("DATA", type, size: size, count: size == 0 ? 9 : 48 / size)
      + [UInt8](repeating: 0, count: size == 0 ? 0 : 48)
    let entry = try #require(entries(in: bytes).first)
    #expect(throws: FileError.damaged(position: 8)) { try entry.numbers() }
    #expect(entry.date == nil)
    #expect(entry.texts.count <= 48 && entry.text.count <= 48)
  }
}
