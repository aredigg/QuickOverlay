// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `OuterBox` is a box that is not inside of another one.
///
/// ## Purpose
///
/// These boxes can have hundreds of gigabytes, so only their place is known. Their content is read
/// when it is needed.
public struct OuterBox: Equatable, Sendable {
  /// `type` tells what the box holds.
  ///
  /// `FourCharacterCode`. `moov` for the index, and `mdat` for pictures, sound and other data.
  public let type: FourCharacterCode

  /// `content` is where the content is.
  ///
  /// `Range<Int>`. In bytes from the start of the file. Never outside of it.
  public let content: Range<Int>
}
