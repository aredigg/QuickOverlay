// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

extension [UInt8] {
  /// `gpmf(_:_:size:_:)` writes values as a GoPro does.
  ///
  /// - Parameters:
  ///   - key: `FourCharacterCode`. What the values are about, such as `ACCL`.
  ///   - type: `Unicode.Scalar`. A letter that tells how each number is written.
  ///   - size: `Int`. How many bytes belong together, for example all axes of one reading.
  ///   - content: `[UInt8]`. All values. Zeros are added until the length can be divided by four.
  /// - Returns: `[UInt8]`. The complete entry.
  public static func gpmf(
    _ key: FourCharacterCode, _ type: Unicode.Scalar, size: Int, _ content: [UInt8]
  ) -> [UInt8] {
    let rest = [UInt8](repeating: 0, count: (4 - content.count % 4) % 4)
    return gpmfHeader(key, type, size: size, count: content.count / size) + content + rest
  }

  /// `gpmf(_:_:axes:_:)` writes whole numbers as a GoPro does.
  ///
  /// - Parameters:
  ///   - key: `FourCharacterCode`. What the numbers are about.
  ///   - type: `Unicode.Scalar`. A letter that tells how each number is written, such as `s`.
  ///   - axes: `Int`. How many numbers belong to one reading.
  ///   - numbers: `[Number]`. All numbers, one reading after the other.
  /// - Returns: `[UInt8]`. The complete entry.
  public static func gpmf<Number: FixedWidthInteger>(
    _ key: FourCharacterCode, _ type: Unicode.Scalar, axes: Int = 1, _ numbers: [Number]
  ) -> [UInt8] {
    gpmf(key, type, size: axes * Number.bitWidth / 8, numbers.flatMap { number($0) })
  }

  /// `gpmf(_:_:)` writes a text as a GoPro does.
  ///
  /// - Parameters:
  ///   - key: `FourCharacterCode`. What the text is about.
  ///   - text: `String`. Only characters from Latin-1, which has one byte for each.
  /// - Returns: `[UInt8]`. The complete entry.
  public static func gpmf(_ key: FourCharacterCode, _ text: String) -> [UInt8] {
    gpmf(key, "c", size: 1, text.unicodeScalars.map { UInt8($0.value) })
  }

  /// `gpmf(_:holding:)` writes an entry that holds other entries.
  ///
  /// - Parameters:
  ///   - key: `FourCharacterCode`. What the entries have in common, such as `DEVC` for one device.
  ///   - entries: `[UInt8]...`. The other entries.
  /// - Returns: `[UInt8]`. The complete entry. If it is too long for bytes to be counted, groups of
  ///   four or more are counted instead, and zeros fill the last one.
  public static func gpmf(_ key: FourCharacterCode, holding entries: [UInt8]...) -> [UInt8] {
    let content = Array(entries.joined())
    let limit = Int(UInt16.max)
    let size = content.count > limit ? (content.count / limit / 4 + 1) * 4 : 1
    let rest = [UInt8](repeating: 0, count: (size - content.count % size) % size)
    return gpmf(key, "\0", size: size, content + rest)
  }

  /// `gpmfHeader(_:_:size:count:)` writes the start of an entry, also one with a wrong length.
  ///
  /// - Parameters:
  ///   - key: `FourCharacterCode`. What the entry is about.
  ///   - type: `Unicode.Scalar`. A letter that tells what it holds.
  ///   - size: `Int`. How many bytes belong together.
  ///   - count: `Int`. How many such groups there are.
  /// - Returns: `[UInt8]`. The first 8 bytes of the entry.
  public static func gpmfHeader(
    _ key: FourCharacterCode, _ type: Unicode.Scalar, size: Int, count: Int
  ) -> [UInt8] {
    number(key.number) + [UInt8(type.value), UInt8(size)] + number(UInt16(count))
  }
}
