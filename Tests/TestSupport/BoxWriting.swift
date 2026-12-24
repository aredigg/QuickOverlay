// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

extension [UInt8] {
  /// `number(_:)` writes a whole number as video files do.
  ///
  /// - Parameter value: `Number`. The type of the number decides how many bytes there are.
  /// - Returns: `[UInt8]`. The most significant byte is first.
  public static func number<Number: FixedWidthInteger>(_ value: Number) -> [UInt8] {
    (0..<Number.bitWidth / 8).reversed().map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) }
  }

  /// `box(_:_:)` writes a box of a video file.
  ///
  /// - Parameters:
  ///   - type: `FourCharacterCode`. What the box holds.
  ///   - content: `[UInt8]...`. The content in several parts, which can be boxes too.
  /// - Returns: `[UInt8]`. The box with its length and type.
  public static func box(_ type: FourCharacterCode, _ content: [UInt8]...) -> [UInt8] {
    let content = Array(content.joined())
    return header(type, length: UInt32(content.count + 8)) + content
  }

  /// `header(_:length:)` writes the start of a box, also one with a wrong length.
  ///
  /// - Parameters:
  ///   - type: `FourCharacterCode`. What the box holds.
  ///   - length: `UInt32`. The length of the box with these 8 bytes.
  /// - Returns: `[UInt8]`. The first 8 bytes of the box.
  public static func header(_ type: FourCharacterCode, length: UInt32) -> [UInt8] {
    number(length) + number(type.number)
  }

  /// `longHeader(_:length:)` writes the start of a box that can be larger than four gigabytes.
  ///
  /// - Parameters:
  ///   - type: `FourCharacterCode`. What the box holds.
  ///   - length: `UInt64`. The length of the box with these 16 bytes.
  /// - Returns: `[UInt8]`. The first 16 bytes of the box.
  public static func longHeader(_ type: FourCharacterCode, length: UInt64) -> [UInt8] {
    number(UInt32(1)) + number(type.number) + number(length)
  }
}
