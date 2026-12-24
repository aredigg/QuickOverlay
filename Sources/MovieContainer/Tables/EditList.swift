// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `EditList` reads when each part of a track is shown.
///
/// ## Purpose
///
/// The list counts when something is shown in the parts of a second that the video uses, and the
/// place in the track in those of the track. All sums are made with these whole numbers, so no
/// rounding errors collect.
struct EditList {
  /// `segments` holds all parts that are shown.
  ///
  /// `[TrackSegment]`. In the order in which they are shown. Empty if nothing of the track is
  /// shown.
  let segments: [TrackSegment]

  /// `init(_:track:movie:end:)` reads the content of the box `elst`.
  ///
  /// An entry that starts at -1 shows nothing for a while. Everything after it is shown later.
  ///
  /// - Parameters:
  ///   - table: `ByteView?`. Version 1 has 64 bits for each time, and version 0 has 32. The whole
  ///     track is shown if there is no list, or if it is empty.
  ///   - track: `TimeHeader`. How the track counts.
  ///   - movie: `TimeHeader`. How the video counts.
  ///   - lastEnd: `TrackTime?`. Where the track ends, if it has fragments. They are written after
  ///     the list, so the last part goes on until there, whatever the list says.
  /// - Throws: `FileError`. `damaged` if the list is cut off, or if a time in it is impossible.
  init(
    _ table: ByteView?, track: TimeHeader, movie: TimeHeader, end lastEnd: TrackTime?
  ) throws(FileError) {
    let count = Int(try table?.number(at: 4, as: UInt32.self) ?? 0)
    guard let table, count > 0 else {
      let whole = TrackSegment(length: track.duration)
      segments = [lastEnd.map(whole.extended) ?? whole]
      return
    }
    let isLong = try table.number(at: 0, as: UInt8.self) == 1
    let size = isLong ? 20 : 12
    var segments: [TrackSegment] = []
    var shown: Int64 = 0
    for index in 0..<count {
      let entry = try table.part(at: 8 + index * size, count: size)
      let length =
        isLong
        ? try entry.number(at: 0, as: Int64.self) : Int64(try entry.number(at: 0, as: UInt32.self))
      let start =
        isLong
        ? try entry.number(at: 8, as: Int64.self) : Int64(try entry.number(at: 4, as: Int32.self))
      let speed = try entry.number(at: size - 4, as: Int32.self)
      let (end, isTooLong) = shown.addingReportingOverflow(length)
      guard length >= 0, speed >= 0, !isTooLong,
        let first = VideoTime(count: shown, timescale: movie.timescale),
        let last = VideoTime(count: end, timescale: movie.timescale),
        let place = TrackTime(count: start, timescale: track.timescale)
      else { throw entry.damage() }
      if start != -1 {
        let segment = TrackSegment(from: place, speed: speed, shown: first..<last)
        segments.append(index == count - 1 ? lastEnd.map(segment.extended) ?? segment : segment)
      }
      shown = end
    }
    self.segments = segments
  }
}
