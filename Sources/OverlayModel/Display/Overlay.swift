// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `Overlay` tells what is drawn onto a video.
///
/// ## Purpose
///
/// Each picture depends only on the overlay and on one moment. So the preview and the export can
/// ask for any moment, in any order and on any thread, and both get the same.
public protocol Overlay: Sendable {
  /// `list(at:with:)` returns everything that is seen at a moment.
  ///
  /// - Parameters:
  ///   - moment: `VideoTime`. When the picture of the video appears, in the whole recording.
  ///   - typesetter: `Typesetter`. Arranges the texts. Every thread has one of its own.
  /// - Returns: `DisplayList`. From back to front.
  func list(at moment: VideoTime, with typesetter: Typesetter) -> DisplayList
}
