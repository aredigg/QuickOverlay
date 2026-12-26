// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayModel
import simd

/// `Footage` tells the graphics processor where a video is, and what its numbers mean.
///
/// ## Purpose
///
/// The same structure is written in Metal's language in `Video.metal`. A test compares both.
struct Footage: BitwiseCopyable {
  /// `mixture` turns what is stored into red, green and blue.
  ///
  /// `simd_float4x3`. The columns belong to the brightness, to the tints for blue and red, and to
  /// what is added.
  let mixture: simd_float4x3

  /// `colors` turns light in the colors of the video into light in the colors of sRGB.
  ///
  /// `simd_float3x3`. Changes nothing for HD video.
  let colors: simd_float3x3

  /// `curve` tells how much light a number stands for.
  ///
  /// `LightCurve`. The same for red, green and blue.
  let curve: LightCurve

  /// `start` is where the upper left corner of the picture is in the video.
  ///
  /// `SIMD2<Float>`. In points of the video, from the upper left corner as it is stored.
  let start: SIMD2<Float>

  /// `right` is how far a pixel to the right moves in the video.
  ///
  /// `SIMD2<Float>`. In points of the video.
  let right: SIMD2<Float>

  /// `down` is how far a pixel down moves in the video.
  ///
  /// `SIMD2<Float>`. In points of the video.
  let down: SIMD2<Float>

  /// `low` is where the part of the video starts that may be seen.
  ///
  /// `SIMD2<Float>`. In points of the video. The smallest place from the left and from above.
  let low: SIMD2<Float>

  /// `high` is where that part ends.
  ///
  /// `SIMD2<Float>`. In points of the video. The largest place from the left and from above.
  let high: SIMD2<Float>

  /// `share` tells how many tints there are for each point.
  ///
  /// `SIMD2<Float>`. Next to each other and below each other. Half a tint in both directions for
  /// almost all videos.
  let share: SIMD2<Float>

  /// `shift` tells how far the tints are from where they would be in the middle of their points.
  ///
  /// `SIMD2<Float>`. In tints. It is added to a place in the video.
  let shift: SIMD2<Float>

  /// `init(of:in:)` lets the part of a video that may be seen fill a picture.
  ///
  /// - Parameters:
  ///   - video: `VideoPicture`. The picture of the video.
  ///   - size: `PictureSize`. The size of the picture that is drawn.
  init(of video: VideoPicture, in size: PictureSize) {
    let mixture = video.colors.mixture(from: video.storage).columns
    let colors = video.colors.primaries.toSRGB.columns
    self.mixture = simd_float4x3(
      SIMD3<Float>(mixture.0), SIMD3<Float>(mixture.1), SIMD3<Float>(mixture.2),
      SIMD3<Float>(mixture.3))
    self.colors = simd_float3x3(
      SIMD3<Float>(colors.0), SIMD3<Float>(colors.1), SIMD3<Float>(colors.2))
    curve = video.colors.curve
    let (points, tints) = (video.sizes[0], video.sizes[1])
    let share = 1 / (points / tints).rounded(.toNearestOrAwayFromZero)
    let framing = video.framing
    let end = framing.start + framing.right + framing.down
    start = SIMD2<Float>(framing.start * points)
    right = SIMD2<Float>(framing.right * points / Double(size.width))
    down = SIMD2<Float>(framing.down * points / Double(size.height))
    low = SIMD2<Float>(simd_min(framing.start, end) * points)
    high = SIMD2<Float>(simd_max(framing.start, end) * points)
    self.share = SIMD2<Float>(share)
    shift = SIMD2<Float>(-video.colors.location * (1 - share) / 2)
  }
}
