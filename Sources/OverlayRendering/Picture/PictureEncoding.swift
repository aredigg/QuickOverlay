// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayModel

/// `PictureEncoding` tells what the numbers of a finished picture mean.
///
/// ## Purpose
///
/// Everything is drawn as amounts of light, because only light can be mixed correctly. Files hold
/// other numbers, and every program expects its own kind.
public enum PictureEncoding: Sendable, Hashable {
  /// `Transparency` tells if the colors already contain the opacity.
  ///
  /// ## Purpose
  ///
  /// Programs that expect the wrong kind show dark or bright borders around everything.
  public enum Transparency: Sendable {
    /// `premultiplied` makes a color darker where it is transparent, as if it lay on black.
    case premultiplied

    /// `straight` keeps the full color everywhere. Only the opacity tells how much is seen.
    case straight
  }

  /// `light` holds amounts of light in the colors of sRGB, already multiplied by the opacity. The
  /// screen can show it, and the app mixes it with the video.
  case light

  /// `encoded(_:_:)` holds the numbers of design programs. Colors that the space lacks are replaced
  /// by its nearest ones.
  ///
  /// - Parameters:
  ///   - space: `DisplayColor.Space`. How the numbers are meant.
  ///   - transparency: `Transparency`. If the colors contain the opacity.
  case encoded(_ space: DisplayColor.Space, _ transparency: Transparency)
}
