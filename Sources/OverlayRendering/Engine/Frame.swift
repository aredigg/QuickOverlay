// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Metal

/// `Frame` is a picture that is about to be drawn.
///
/// ## Purpose
///
/// Keeps together what belongs to the same picture on its way to the graphics processor.
struct Frame {
  /// `plan` tells what the overlay shows.
  ///
  /// `DrawingPlan`. Made for the size of the picture.
  let plan: DrawingPlan

  /// `backdrop` is what is behind the overlay.
  ///
  /// `Backdrop`. Fills the picture.
  let backdrop: Backdrop

  /// `size` is how large the picture is.
  ///
  /// `PictureSize`. The same as that of the target.
  let size: PictureSize

  /// `target` is where the picture is drawn.
  ///
  /// `any MTLTexture`. What it shows before does not matter.
  let target: any MTLTexture

  /// `residency` names the memory of the target if this belongs to the screen.
  ///
  /// `(any MTLResidencySet)?`. macOS looks after it. `nil` if the target is our own.
  var residency: (any MTLResidencySet)?

  /// `encoding` tells what the numbers of the picture shall mean.
  ///
  /// `PictureEncoding`. As it was asked for.
  let encoding: PictureEncoding

  /// `video` is the picture of the video that is needed.
  ///
  /// `VideoPicture?`. `nil` if something else is behind the overlay.
  var video: VideoPicture? { if case .video(let video) = backdrop { video } else { nil } }
}
