// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `TimeHeader` is what the header of a video and the header of a track have in common.
///
/// ## Purpose
///
/// All times in a file are whole numbers. Only this header tells what they count.
struct TimeHeader {
  /// `timescale` tells how many parts a second is divided into.
  ///
  /// `UInt32`. Never zero.
  let timescale: UInt32

  /// `length` is how long the video or the track is.
  ///
  /// `Int64`. In such parts. Zero if the file does not tell.
  let length: Int64

  /// `duration` is the same length in ordinary time.
  ///
  /// `Duration`. Zero if the file does not tell.
  let duration: Duration

  /// `init(_:)` reads the content of the box `mvhd` or `mdhd`.
  ///
  /// - Parameter content: `ByteView`. Version 1 has 64 bits for each time, and version 0 has 32.
  ///   The largest number means that the length is unknown.
  /// - Throws: `FileError`. `damaged` if it is too short, or if a second has no parts.
  init(_ content: ByteView) throws(FileError) {
    let isLong = try content.number(at: 0, as: UInt8.self) == 1
    let place = isLong ? 20 : 12
    if isLong {
      length = max(0, try content.number(at: place + 4, as: Int64.self))
    } else {
      let number = try content.number(at: place + 4, as: UInt32.self)
      length = number == .max ? 0 : Int64(number)
    }
    timescale = try content.number(at: place, as: UInt32.self)
    let start = TrackTime(nanoseconds: 0)
    guard let end = TrackTime(count: length, timescale: timescale) else {
      throw content.damage(at: place)
    }
    duration = start.duration(to: end)
  }
}
