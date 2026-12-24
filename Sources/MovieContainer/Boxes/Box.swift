// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `Box` is one block of a video file, such as a track or a list of lengths.
///
/// ## Purpose
///
/// MP4 and MOV files consist of boxes, and many of them hold other boxes. This one is held in
/// memory. The largest ones, with pictures and sound, are described by `OuterBox` instead.
public struct Box: Sendable {
  /// `type` tells what the box holds.
  ///
  /// `FourCharacterCode`. Defined by ISO 14496-12, by Apple for QuickTime, or by the camera maker.
  public let type: FourCharacterCode

  /// `content` is what follows after length and type.
  ///
  /// `ByteView`. Numbers, text or other boxes.
  public let content: ByteView
}

extension [Box] {
  /// `subscript(_:)` finds a box by its type.
  ///
  /// - Parameter type: `FourCharacterCode`. What the box holds.
  /// - Returns: `ByteView?`. The content of the first box of this type. `nil` if there is none.
  subscript(type: FourCharacterCode) -> ByteView? {
    first { $0.type == type }?.content
  }
}

extension ByteView {
  /// `boxes()` divides this part of a file into its boxes, without telling what is wrong with it.
  ///
  /// - Returns: `[Box]`. In the order of the file, up to the first one with an impossible length.
  func boxes() -> [Box] {
    var unused: [FileError] = []
    return boxes(noting: &unused)
  }

  /// `largestCount` is the largest number of boxes inside of another one that is believed.
  ///
  /// `Int`. Real files have less than a hundred. A damaged file could otherwise fill the memory
  /// with millions of empty boxes.
  private static let largestCount = 10_000

  /// `boxes(noting:)` divides this part of a file into its boxes.
  ///
  /// A rest that is too short for a box is left out. QuickTime writes four zeros there.
  ///
  /// - Parameter problems: `inout [FileError]`. A box with an impossible length is added to it, and
  ///   also the first one of too many. The boxes before it can still be used, but nothing after it
  ///   can be found.
  /// - Returns: `[Box]`. In the order of the file.
  func boxes(noting problems: inout [FileError]) -> [Box] {
    var boxes: [Box] = []
    var offset = 0
    do throws(FileError) {
      while count - offset >= 8 {
        guard boxes.count < Self.largestCount else { throw damage(at: offset) }
        let rest = try rest(from: offset)
        let header = try BoxHeader(rest, space: rest.count)
        let content = try rest.part(at: header.content.lowerBound, count: header.content.count)
        boxes.append(Box(type: header.type, content: content))
        offset += header.content.upperBound
      }
    } catch {
      problems.append(error)
    }
    return boxes
  }
}
