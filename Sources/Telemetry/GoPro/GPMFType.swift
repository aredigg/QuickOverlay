// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `GPMFType` tells how the values of an entry are written.
///
/// ## Purpose
///
/// GoPro uses one letter for each way of writing a value. Everything that depends on this letter is
/// here, so a new one has to be added in only one place.
enum GPMFType: Character, Sendable {
  /// `entries` means that an entry holds other entries.
  case entries = "\0"

  /// `structure` means that each reading consists of different values. The entry `TYPE` before it
  /// lists their letters.
  case structure = "?"

  /// `compressed` means that the values have to be unpacked first.
  case compressed = "#"

  /// `int8` is a whole number with a sign.
  case int8 = "b"

  /// `uint8` is a whole number without a sign.
  case uint8 = "B"

  /// `int16` is a whole number with a sign.
  case int16 = "s"

  /// `uint16` is a whole number without a sign.
  case uint16 = "S"

  /// `int32` is a whole number with a sign.
  case int32 = "l"

  /// `uint32` is a whole number without a sign.
  case uint32 = "L"

  /// `int64` is a whole number with a sign.
  case int64 = "j"

  /// `uint64` is a whole number without a sign.
  case uint64 = "J"

  /// `float32` is a decimal number with about seven digits.
  case float32 = "f"

  /// `float64` is a decimal number with about 16 digits.
  case float64 = "d"

  /// `fixed32` is a decimal number with 16 bits before the point and 16 after it.
  case fixed32 = "q"

  /// `fixed64` is a decimal number with 32 bits before the point and 32 after it.
  case fixed64 = "Q"

  /// `latin` is a character from Latin-1.
  case latin = "c"

  /// `utf8` is one byte of a text in UTF-8.
  case utf8 = "u"

  /// `code` is a name of four characters.
  case code = "F"

  /// `date` is a date with a time of day in UTC, written with 16 characters.
  case date = "U"

  /// `identifier` is a number of 16 bytes that is different for everything in the world.
  case identifier = "G"

  /// `width` tells how many bytes one value has.
  ///
  /// `Int`. For everything that consists of smaller parts, this is 1.
  var width: Int {
    switch self {
    case .entries, .structure, .compressed, .int8, .uint8, .latin, .utf8: 1
    case .int16, .uint16: 2
    case .int32, .uint32, .float32, .fixed32, .code: 4
    case .int64, .uint64, .float64, .fixed64: 8
    case .date, .identifier: 16
    }
  }

  /// `isValue` tells if this can be one of several values in a reading.
  ///
  /// `Bool`. `false` for entries that have to be divided or unpacked first.
  var isValue: Bool {
    switch self {
    case .entries, .structure, .compressed: false
    default: true
    }
  }

  /// `isNumber` tells if the values can be used for calculations.
  ///
  /// `Bool`. `false` for texts, dates and identifiers, and for everything that is no single value.
  var isNumber: Bool {
    switch self {
    case .utf8, .date, .identifier: false
    default: isValue
    }
  }

  /// `isText` tells if several values together are one text.
  ///
  /// `Bool`. `true` only for characters.
  var isText: Bool { self == .latin || self == .utf8 }

  /// `isScaled` tells if a scale changes the values.
  ///
  /// `Bool`. `false` for names and characters. They can be read as numbers, but do not measure
  /// anything.
  var isScaled: Bool { isNumber && self != .code && self != .latin }

  /// `numbers(in:at:step:count:)` reads values that lie at equal distances.
  ///
  /// - Parameters:
  ///   - content: `ByteView`. The bytes of an entry.
  ///   - offset: `Int`. Where the first value starts.
  ///   - step: `Int`. How many bytes there are from one value to the next.
  ///   - count: `Int`. How many values to read.
  /// - Returns: `[Double]`. The values. Codes and characters are given as whole numbers, and
  ///   everything else that is no number as `Double.nan`.
  /// - Throws: `FileError`. `damaged` if a value is not inside of the content.
  func numbers(
    in content: ByteView, at offset: Int, step: Int, count: Int
  ) throws(FileError) -> [Double] {
    var numbers: [Double] = []
    numbers.reserveCapacity(count)
    for place in (0..<count).lazy.map({ offset + $0 * step }) {
      let number: Double =
        switch self {
        case .int8: Double(try content.number(at: place, as: Int8.self))
        case .uint8, .latin: Double(try content.number(at: place, as: UInt8.self))
        case .int16: Double(try content.number(at: place, as: Int16.self))
        case .uint16: Double(try content.number(at: place, as: UInt16.self))
        case .int32: Double(try content.number(at: place, as: Int32.self))
        case .uint32, .code: Double(try content.number(at: place, as: UInt32.self))
        case .int64: Double(try content.number(at: place, as: Int64.self))
        case .uint64: Double(try content.number(at: place, as: UInt64.self))
        case .float32:
          Double(Float(bitPattern: try content.number(at: place, as: UInt32.self)))
        case .float64: Double(bitPattern: try content.number(at: place, as: UInt64.self))
        case .fixed32: Double(try content.number(at: place, as: Int32.self)) / 0x1p16
        case .fixed64: Double(try content.number(at: place, as: Int64.self)) / 0x1p32
        case .entries, .structure, .compressed, .utf8, .date, .identifier: .nan
        }
      numbers.append(number)
    }
    return numbers
  }
}
