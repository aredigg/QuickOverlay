// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation
public import OverlayRendering

/// `ShownPicture` is a picture of a recording that is seen at the moment.
///
/// ## Purpose
///
/// Keeps a picture together with its exact time. Everything that is drawn onto it, and every value
/// that is shown beside it, is taken from this time.
public struct ShownPicture: Sendable {
  /// `number` tells which picture this is.
  ///
  /// `Int`. Its place in the list of all pictures. The first one is 0.
  public let number: Int

  /// `time` is when the picture appears.
  ///
  /// `VideoTime`. In the whole recording.
  public let time: VideoTime

  /// `picture` is what is seen.
  ///
  /// `VideoPicture`. In the memory of the decoder.
  public let picture: VideoPicture
}
