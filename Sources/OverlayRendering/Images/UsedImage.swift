// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics

/// `UsedImage` is an image that an element of a frame needs.
///
/// ## Purpose
///
/// The plan of a frame is made without a graphics processor. What must be in its memory is written
/// down here, and looked up later.
struct UsedImage {
  /// `element` is what needs the image.
  ///
  /// `Int`. The place in ``DrawingPlan/elements``.
  let element: Int

  /// `image` is what to show.
  ///
  /// `CGImage`. With its own size and its own kind of numbers.
  let image: CGImage

  /// `levels` tells in which sizes the image is kept.
  ///
  /// `ImageLevels`. Always the same for the same image.
  let levels: ImageLevels
}
