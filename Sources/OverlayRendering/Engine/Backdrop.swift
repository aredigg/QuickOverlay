// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `Backdrop` is what is behind the overlay.
///
/// ## Purpose
///
/// The same overlay can be seen on the video, or alone. It fills the whole picture.
public enum Backdrop: Sendable {
  /// `nothing` leaves the picture transparent.
  case nothing

  /// `checks` are gray squares, as in other programs that work with transparent pictures.
  ///
  /// They show what is transparent, and how much.
  case checks

  /// `video(_:)` is a picture of a video.
  ///
  /// `VideoPicture`. It is stretched if it has another shape.
  case video(VideoPicture)
}
