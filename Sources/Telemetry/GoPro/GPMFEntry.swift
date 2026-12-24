// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `GPMFEntry` is one piece of the telemetry of a GoPro: some values, and what they are about.
///
/// ## Purpose
///
/// GPMF is GoPro's format for telemetry. A recording consists of entries. Some of them hold other
/// entries, for example everything from one sensor. Those are only read when somebody asks for
/// them, so a damaged file cannot nest them endlessly.
struct GPMFEntry: Sendable {
  /// `key` tells what the values are about.
  ///
  /// `FourCharacterCode`. Such as `ACCL` for acceleration. The camera maker defines them.
  let key: FourCharacterCode

  /// `type` tells how the values are written.
  ///
  /// `GPMFType?`. `nil` if this app does not know the letter.
  let type: GPMFType?

  /// `size` is how many bytes one reading has.
  ///
  /// `Int`. One reading can consist of several values, for example three axes.
  let size: Int

  /// `count` tells how many readings there are.
  ///
  /// `Int`. Can be zero, for example if there are no faces in a picture.
  let count: Int

  /// `content` holds the values.
  ///
  /// `ByteView`. Exactly `size` times `count` bytes.
  let content: ByteView

  /// `length` is how many bytes the whole entry has.
  ///
  /// `Int`. With its start, and with the zeros after it.
  var length: Int { 8 + (content.count + 3) / 4 * 4 }

  /// `numbers()` reads all values as numbers.
  ///
  /// - Returns: `[Double]`. All values of the first reading, then those of the next one.
  /// - Throws: `FileError`. `damaged` if these are no numbers, or if a reading does not consist of
  ///   whole values.
  func numbers() throws(FileError) -> [Double] {
    guard let type, type.isNumber, size > 0, size % type.width == 0 else { throw content.damage() }
    return try type.numbers(
      in: content, at: 0, step: type.width, count: content.count / type.width)
  }

  /// `text` is the whole content as one text.
  ///
  /// `String`. Without the zeros at its end.
  var text: String { text(at: 0, count: content.count) }

  /// `texts` is the content with one text for each reading.
  ///
  /// `[String]`. Such as one unit for each axis. Without the zeros at their ends.
  var texts: [String] {
    (0..<count).map { text(at: $0 * size, count: size) }
  }

  /// `date` is the content as a date.
  ///
  /// `ClockTime?`. GoPro writes year, month, day, hour, minute and second with two digits each,
  /// then a point and three digits. `nil` if this is anything else, or if there is no such time.
  var date: ClockTime? {
    let parts = text.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.map(\.utf8.count) == [12, 3], !text.contains("+"),
      let whole = UInt64(parts[0]), let rest = UInt64(parts[1])
    else { return nil }
    let fields = [1e10, 1e8, 1e6, 1e4, 1e2, 1].map { Int(whole / UInt64($0) % 100) }
    let second = ClockTime(
      year: 2000 + fields[0], month: fields[1], day: fields[2], hour: fields[3],
      minute: fields[4], second: fields[5])
    return second?.advanced(by: .milliseconds(rest))
  }

  /// `text(at:count:)` reads a part of the content as text.
  ///
  /// - Parameters:
  ///   - offset: `Int`. Where the text starts.
  ///   - length: `Int`. How many bytes it has.
  /// - Returns: `String`. In Latin-1, unless the entry says that it is UTF-8. The groups of an
  ///   identifier are divided by lines, as everywhere else.
  private func text(at offset: Int, count length: Int) -> String {
    let bytes = (try? content.numbers(at: offset, count: length, as: UInt8.self)) ?? []
    guard type != .identifier else {
      let digits = bytes.map { String($0 >> 4, radix: 16) + String($0 & 15, radix: 16) }
      let groups = [0..<4, 4..<6, 6..<8, 8..<10, 10..<16].filter { $0.upperBound <= length }
      return groups.map { digits[$0].joined() }.joined(separator: "-").uppercased()
    }
    let used = bytes.prefix((bytes.lastIndex { $0 != 0 } ?? -1) + 1)
    return type == .utf8
      ? String(decoding: used, as: UTF8.self)
      : String(String.UnicodeScalarView(used.map { Unicode.Scalar($0) }))
  }
}

extension GPMFEntry {
  /// `init(_:)` reads the entry that starts here.
  ///
  /// - Parameter bytes: `ByteView`. The entry, and everything after it.
  /// - Throws: `FileError`. `damaged` if it is longer than the bytes, or if its key has other
  ///   characters than letters, digits and spaces. GoPro does not allow others.
  init(_ bytes: ByteView) throws(FileError) {
    key = try bytes.code(at: 0)
    guard key.isAllowedInTelemetry else { throw bytes.damage() }
    let letter = Unicode.Scalar(try bytes.number(at: 4, as: UInt8.self))
    type = GPMFType(rawValue: Character(letter))
    size = Int(try bytes.number(at: 5, as: UInt8.self))
    count = Int(try bytes.number(at: 6, as: UInt16.self))
    content = try bytes.part(at: 8, count: size * count)
  }
}

extension ByteView {
  /// `entries(noting:)` divides this part of a recording into its entries.
  ///
  /// - Parameter problems: `inout [FileError]`. The first damaged entry is added to it. Those
  ///   before it can still be used, but nothing after it can be found.
  /// - Returns: `[GPMFEntry]`. In the order of the file. Zeros between them are skipped, and a rest
  ///   that is too short for an entry is left out.
  func entries(noting problems: inout [FileError]) -> [GPMFEntry] {
    var entries: [GPMFEntry] = []
    var offset = 0
    do {
      while count - offset >= 8 {
        guard try number(at: offset, as: UInt32.self) != 0 else {
          offset += 4
          continue
        }
        let entry = try GPMFEntry(rest(from: offset))
        entries.append(entry)
        offset += entry.length
      }
    } catch {
      problems.append(error)
    }
    return entries
  }
}

extension FourCharacterCode {
  /// `isAllowedInTelemetry` tells if this can be the name of an entry.
  ///
  /// `Bool`. `false` if there are other characters than letters, digits and spaces.
  fileprivate var isAllowedInTelemetry: Bool {
    [24, 16, 8, 0].allSatisfy { shift in
      switch UInt8(truncatingIfNeeded: number >> shift) {
      case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"),
        UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: " "):
        true
      default: false
      }
    }
  }
}
