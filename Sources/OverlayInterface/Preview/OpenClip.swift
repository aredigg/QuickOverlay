// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MediaPipeline
import MovieContainer
import OverlayFoundation
import OverlayRendering

/// `OpenClip` is a recording that can be played.
///
/// ## Purpose
///
/// Keeps together what belongs to the same recording. While another one is being opened, there are
/// two of them.
@MainActor struct OpenClip: Identifiable {
  /// `request` tells which recording this is.
  ///
  /// `ProjectPreview.Request`. For what it was opened.
  let request: ProjectPreview.Request

  /// `name` is what the user calls the recording.
  ///
  /// `String`. VoiceOver reads it.
  let name: String

  /// `size` is how large the pictures are.
  ///
  /// `PictureSize`. As they are seen, so an upright video is higher than wide.
  let size: PictureSize

  /// `player` plays the recording.
  ///
  /// `PreviewPlayer`. It stands still at first.
  let player: PreviewPlayer

  /// `screens` show the pictures.
  ///
  /// `ClipScreens`. They belong to this player.
  let screens: ClipScreens

  /// `telemetry` puts on the screen what the camera has measured.
  ///
  /// `TelemetryReading`. It can come later than the first picture.
  let telemetry: TelemetryReading

  /// `items` keeps the overlay up to date.
  ///
  /// `ShownItems`. Follows the project as long as the recording is open.
  let items: ShownItems

  /// `screen` shows the pictures in the window of the project.
  ///
  /// `PreviewScreen`. Always there.
  var screen: PreviewScreen { screens.main }

  /// `time` is when the picture appears that is seen.
  ///
  /// `VideoTime`. In the whole recording. If the player is on its way to another picture, this is
  /// the time of that one.
  var time: VideoTime { player.times.starts[screens.number ?? player.target] }

  /// `id` tells two of them apart, even if it is the same recording.
  ///
  /// `ObjectIdentifier`. That of the screen.
  var id: ObjectIdentifier { ObjectIdentifier(screen) }
}
