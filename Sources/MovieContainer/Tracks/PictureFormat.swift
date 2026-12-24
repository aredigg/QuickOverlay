// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `PictureFormat` tells how large the pictures of a video are, and how many there are.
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

  /// `init(_:entry:rate:)` finds the size in the description of a track.
  ///
  /// A file can state the size in three places. The first one that has a size is used, in the same
  /// order as Apple's player does it. The result is `nil` if there is none.
  ///
  /// - Parameters:
  ///   - track: `[Box]`. The content of the box `trak`. The size is in the box `tapt` of files from
  ///     Apple's programs, and in the header `tkhd` of all others.
  ///   - entry: `ByteView?`. How the pictures are written. The size of the stored pictures is
  ///     there.
  ///   - rate: `FrameRate?`. How many pictures are shown in a second.
  init?(_ track: [Box], entry: ByteView?, rate: FrameRate?) {
    let header = track["tkhd"]
    let isLong = (try? header?.number(at: 0, as: UInt8.self)) == 1
    let shape = try? header?.numbers(at: isLong ? 52 : 40, count: 11, as: Int32.self)
    let aperture = try? track["tapt"]?.boxes()["clef"]?.numbers(at: 4, count: 2, as: Int32.self)
    let stored = try? entry?.numbers(at: 24, count: 2, as: UInt16.self)
    let sizes = [
      aperture.map { SIMD2(Double($0[0]), Double($0[1])) / 65_536 },
      shape.map { SIMD2(Double($0[9]), Double($0[10])) / 65_536 },
      stored.map { SIMD2(Double($0[0]), Double($0[1])) },
    ]
    guard let size = sizes.compactMap(\.self).first(where: { $0.min() >= 0.5 }) else { return nil }
    let turn = (shape ?? []).map { abs(Double($0)) / 65_536 }
    let turned =
      turn.isEmpty
      ? size : SIMD2(turn[0], turn[1]) * size.x + SIMD2(turn[3], turn[4]) * size.y
    let shown = turned.min() >= 0.5 ? turned : size
    width = Int(shown.x.rounded())
    height = Int(shown.y.rounded())
    self.rate = rate
  }
}
