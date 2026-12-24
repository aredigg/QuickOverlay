// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `BoxHeader` is the start of a box, with its length and type.
///
/// ## Purpose
///
/// Boxes are read from memory and directly from the file. Both use this type, so a wrong length is
/// found in the same way.
struct BoxHeader {
  /// `type` tells what the box holds.
  ///
  /// `FourCharacterCode`. Any four bytes in a damaged file.
  let type: FourCharacterCode

  /// `content` is where the content is.
  ///
  /// `Range<Int>`. Counted from the start of the box. It can end after the end of the file, which
  /// the caller must check.
  let content: Range<Int>

  /// `init(_:space:)` reads the start of a box.
  ///
  /// The length has 32 bits. If it is 1, the real one follows after the type and has 64 bits. If it
  /// is 0, the box fills everything that is left.
  ///
  /// - Parameters:
  ///   - bytes: `ByteView`. Starts with the box. Sixteen bytes are always enough.
  ///   - space: `Int`. How much is left from the start of the box.
  /// - Throws: `FileError`. `damaged` if the length is smaller than the header itself, or too large
  ///   for any file.
  init(_ bytes: ByteView, space: Int) throws(FileError) {
    let length = try bytes.number(at: 0, as: UInt32.self)
    let start = length == 1 ? 16 : 8
    let end: Int? =
      switch length {
      case 0: space
      case 1: Int(exactly: try bytes.number(at: 8, as: UInt64.self))
      default: Int(length)
      }
    guard let end, end >= start else { throw .damaged(position: bytes.position) }
    type = try bytes.code(at: 4)
    content = start..<end
  }
}
