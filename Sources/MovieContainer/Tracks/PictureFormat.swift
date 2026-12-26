// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreMedia
public import OverlayFoundation

/// `PictureFormat` tells how large the pictures of a video are, how they are shown, and how many
/// there are.
///
/// ## Purpose
///
/// An overlay needs the same size and the same frame rate as its video. Phones store upright videos
/// lying on their side, and some cameras store narrow pictures that are shown wider. Here all of
/// this has been taken into account.
public struct PictureFormat: Hashable, Sendable {
  /// `width` is how wide the pictures are on the screen.
  ///
  /// `Int`. In pixels. Never zero.
  public let width: Int

  /// `height` is how high the pictures are on the screen.
  ///
  /// `Int`. In pixels. Never zero.
  public let height: Int

  /// `rate` is how many pictures are shown in a second.
  ///
  /// `FrameRate?`. `nil` if there are no pictures.
  public let rate: FrameRate?

  /// `framing` tells which part of the stored pictures is shown, and which way up.
  ///
  /// `PictureFraming`. Everything, and as it is stored, for most cameras.
  public let framing: PictureFraming

  /// `init(_:header:rate:)` finds out how the pictures of a track are shown.
  ///
  /// A file can state the size in many places, and they can contradict each other. Apple's player
  /// only believes the description of the format. macOS reads it here too, so an overlay always has
  /// the size that the video has in the player. The result is `nil` if macOS cannot read it. The
  /// player does not show such a video either.
  ///
  /// - Parameters:
  ///   - formats: `ByteView`. The descriptions in the box `stsd`. The first one counts.
  ///   - header: `ByteView`. The content of the box `tkhd`. Only used to turn the pictures.
  ///   - rate: `FrameRate?`. How many pictures are shown in a second.
  init?(_ formats: ByteView, header: ByteView, rate: FrameRate?) {
    let bytes = (try? formats.numbers(at: 0, count: formats.count, as: UInt8.self)) ?? []
    var description: CMFormatDescription?
    unsafe CMVideoFormatDescriptionCreateFromBigEndianImageDescriptionData(
      allocator: nil, bigEndianImageDescriptionData: bytes, size: bytes.count,
      stringEncoding: CFStringGetSystemEncoding(), flavor: .isoFamily,
      formatDescriptionOut: &description)
    guard let description else { return nil }
    let shown = description.presentationDimensions()
    guard min(shown.width, shown.height) >= 0.5 else { return nil }
    let stored = description.dimensions
    let part = description.cleanAperture(originIsAtTopLeft: true)
      .applying(CGAffineTransform(scaleX: 1 / Double(stored.width), y: 1 / Double(stored.height)))
    framing = PictureFraming(of: part, header: header)
    let (long, short) = (Int(shown.width.rounded()), Int(shown.height.rounded()))
    (width, height) = framing.right.x == 0 ? (short, long) : (long, short)
    self.rate = rate
  }
}
