// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `SampleList` collects the samples of one track.
///
/// ## Purpose
///
/// Files describe samples in two ways: in the index, and in fragments that follow later. Both add
/// their samples here, so times are counted and limits are checked in one place.
struct SampleList {
  /// `samples` holds all samples that are in the file.
  ///
  /// `[MovieSample]`. In the order in which they are decoded.
  private(set) var samples: [MovieSample] = []

  /// `clock` is when the next sample is decoded.
  ///
  /// `Int64`. In the parts of a second that the track uses. Cannot become too large, because the
  /// number of samples is limited.
  private var clock: Int64 = 0

  /// `room` is the number of samples that can still be added.
  ///
  /// `Int`. Samples that are not in the file count too, so damaged files cannot keep the app busy.
  private(set) var room: Int

  /// `isCutOff` tells if samples are missing.
  ///
  /// `Bool`. `true` if at least one is not completely inside the file.
  private(set) var isCutOff = false

  /// `timescale` tells how many parts the track divides a second into.
  ///
  /// `UInt32`. Never zero.
  private let timescale: UInt32

  /// `fileSize` is the length of the file.
  ///
  /// `Int`. In bytes.
  private let fileSize: Int

  /// `init(timescale:fileSize:room:)` starts an empty list.
  ///
  /// - Parameters:
  ///   - timescale: `UInt32`. How many parts the track divides a second into.
  ///   - fileSize: `Int`. The length of the file in bytes.
  ///   - room: `Int`. How many samples are allowed.
  init(timescale: UInt32, fileSize: Int, room: Int = SampleSizes.largestCount) {
    self.timescale = timescale
    self.fileSize = fileSize
    self.room = room
  }

  /// `reserve(_:)` prepares the memory for many samples.
  ///
  /// - Parameter count: `Int`. How many will follow.
  mutating func reserve(_ count: Int) {
    samples.reserveCapacity(count)
  }

  /// `add(_:duration:delay:)` adds the next sample.
  ///
  /// - Parameters:
  ///   - range: `Range<Int>`. Where it is. If this is not in the file, only its time is counted.
  ///   - duration: `UInt32`. How long it is, in the parts of a second that the track uses.
  ///   - delay: `UInt32`. How much later than decoded it is shown. The highest bit is a minus sign,
  ///     also in older files that do not say so, because no real delay is that long.
  /// - Returns: `Bool`. `false` if its time is impossible, or if there are too many samples.
  mutating func add(_ range: Range<Int>, duration: UInt32, delay: UInt32) -> Bool {
    let start = clock + Int64(Int32(bitPattern: delay))
    guard room > 0, let first = TrackTime(count: start, timescale: timescale),
      let last = TrackTime(count: start + Int64(duration), timescale: timescale)
    else { return false }
    clock += Int64(duration)
    room -= 1
    if range.lowerBound >= 0, range.upperBound <= fileSize {
      samples.append(MovieSample(range: range, time: first..<last))
    } else {
      isCutOff = true
    }
    return true
  }
}
