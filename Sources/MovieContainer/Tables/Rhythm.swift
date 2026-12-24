// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `Rhythm` finds out how many pictures a video has in a second.
///
/// ## Purpose
///
/// Files do not state the frame rate, only how long each picture lasts. The plain average would be
/// wrong for most videos, because the last picture often has another length than all others.
struct Rhythm {
  /// `rows` holds how long the pictures last.
  ///
  /// `[(pictures: Int, duration: UInt32)]`. One entry for pictures next to each other that last
  /// equally long. The duration is in the parts of a second that the track uses.
  private var rows: [(pictures: Int, duration: UInt32)] = []

  /// `room` is the number of pictures that can still be counted.
  ///
  /// `Int`. A damaged file can promise more than any video has.
  private var room = SampleSizes.largestCount

  /// `add(_:duration:)` counts pictures that follow each other.
  ///
  /// - Parameters:
  ///   - pictures: `Int`. How many there are.
  ///   - duration: `UInt32`. How long each of them lasts.
  mutating func add(_ pictures: Int, duration: UInt32) {
    let counted = min(pictures, room)
    room -= counted
    if let last = rows.last, last.duration == duration {
      rows[rows.count - 1].pictures += counted
    } else if counted > 0 {
      rows.append((counted, duration))
    }
  }

  /// `rate(timescale:)` tells how many pictures there are in a second.
  ///
  /// - Parameter timescale: `UInt32`. How many parts the track divides a second into.
  /// - Returns: `FrameRate?`. The exact rate if at least nine of ten pictures last equally long,
  ///   and otherwise the average. `nil` if there are no pictures.
  func rate(timescale: UInt32) -> FrameRate? {
    let pictures = rows.reduce(0) { $0 + $1.pictures }
    let usual = usualDuration
    let steady = rows.reduce(0) { $0 + ($1.duration == usual ? $1.pictures : 0) }
    guard steady * 10 < pictures * 9 else {
      return FrameRate(pictures: Int64(timescale), seconds: Int64(usual))
    }
    let length = rows.reduce(0) { $0 + Int64($1.pictures) * Int64($1.duration) }
    return FrameRate(pictures: Int64(pictures) * Int64(timescale), seconds: length)
  }

  /// `usualDuration` is how long more than half of the pictures last.
  ///
  /// `UInt32`. Every picture takes out one with another duration. If one duration is more frequent
  /// than all others together, it is the one that is left. Otherwise it can be any of them.
  private var usualDuration: UInt32 {
    var (usual, lead) = (UInt32(0), 0)
    for row in rows {
      if row.duration == usual {
        lead += row.pictures
      } else if row.pictures > lead {
        (usual, lead) = (row.duration, row.pictures - lead)
      } else {
        lead -= row.pictures
      }
    }
    return usual
  }
}
