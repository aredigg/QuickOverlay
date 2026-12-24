// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `TrackFragment` describes the samples of one track in a fragment.
///
/// ## Purpose
///
/// Knows where the data of these samples start, and what applies to all of them.
///
/// Some files also state when the first sample starts. This is ignored, because Apple's player
/// ignores it too. It shows one picture after the other, and telemetry has to stay beside them.
struct TrackFragment {
  /// `track` is the number of the track.
  ///
  /// `UInt32`. The same as in the index.
  let track: UInt32

  /// `defaults` holds what applies to all samples that do not say something else.
  ///
  /// `SampleDefaults`. From the fragment itself, or from the index.
  private let defaults: SampleDefaults

  /// `runs` holds the samples.
  ///
  /// `[SampleRun]`. In the order of time.
  private let runs: [SampleRun]

  /// `base` is where the data of the fragment start.
  ///
  /// `Int`. In bytes from the start of the file. Limited so that no sum with it can become too
  /// large.
  private let base: Int

  /// `init(_:fragment:previous:defaults:)` reads the content of the box `traf`.
  ///
  /// - Parameters:
  ///   - content: `ByteView`. All of its bytes.
  ///   - fragment: `Int`. Where the whole fragment starts in the file.
  ///   - previous: `TrackFragment?`. The track before it in the same fragment. In older files, the
  ///     data of this track follow after those of the other.
  ///   - defaults: `[UInt32: SampleDefaults]`. What the index says about the samples of each track.
  /// - Throws: `FileError`. `damaged` if something is missing or shorter than it says, or if the
  ///   index does not announce fragments of this track.
  init(
    _ content: ByteView, fragment: Int, previous: TrackFragment?,
    defaults: [UInt32: SampleDefaults]
  ) throws(FileError) {
    var faults: [FileError] = []
    let boxes = content.boxes(noting: &faults)
    guard faults.isEmpty, let header = boxes["tfhd"] else { throw content.damage() }
    let flags = try header.number(at: 0, as: UInt32.self)
    track = try header.number(at: 4, as: UInt32.self)
    guard var own = defaults[track] else { throw header.damage() }
    var place = 8
    if flags & 0x1 != 0 {
      base = min(Int(clamping: try header.number(at: 8, as: UInt64.self)), .max / 2)
      place = 16
    } else if flags & 0x2_0000 != 0 {
      base = fragment
    } else {
      base = previous?.end ?? fragment
    }
    place += flags & 0x2 != 0 ? 4 : 0
    if flags & 0x8 != 0 {
      own.duration = try header.number(at: place, as: UInt32.self)
      place += 4
    }
    if flags & 0x10 != 0 {
      own.size = try header.number(at: place, as: UInt32.self)
    }
    self.defaults = own
    runs = try boxes.filter { $0.type == "trun" }.map { (box) throws(FileError) in
      try SampleRun(box.content)
    }
  }

  /// `add(to:)` adds all samples to a list.
  ///
  /// - Parameter list: `inout SampleList`. The samples of the track before this fragment.
  /// - Throws: `FileError`. `damaged` if there are too many samples, or if a time is impossible.
  ///   The samples before that stay in the list.
  func add(to list: inout SampleList) throws(FileError) {
    var position = base
    for run in runs {
      position = run.offset.map { base + $0 } ?? position
      guard run.count <= list.room else { throw run.damage }
      for sample in run.samples(defaults: defaults) {
        let range = position..<position + sample.size
        guard list.add(range, duration: sample.duration, delay: sample.delay) else {
          throw run.damage
        }
        position = range.upperBound
      }
    }
  }

  /// `add(to:)` counts how long the samples are.
  ///
  /// - Parameter rhythm: `inout Rhythm`. The lengths of the samples before this fragment.
  func add(to rhythm: inout Rhythm) {
    for run in runs {
      run.add(to: &rhythm, defaults: defaults)
    }
  }

  /// `advance(_:)` counts the time of all samples, without looking for their places.
  ///
  /// - Parameter clock: `inout Int128`. When the samples before this fragment end. Afterwards, when
  ///   those in it end. In the parts of a second that the track uses.
  /// - Returns: `Int128`. When the last picture has been shown. This can be later, if pictures are
  ///   stored in another order.
  func advance(_ clock: inout Int128) -> Int128 {
    var end = clock
    for run in runs {
      let times = run.times(defaults: defaults)
      end = max(end, clock + times.end)
      clock += times.length
    }
    return end
  }

  /// `end` is where the data of the last sample end.
  ///
  /// `Int`. In bytes from the start of the file. Limited like the start.
  private var end: Int {
    var position = Int128(base)
    for run in runs {
      position = run.offset.map { Int128(base + $0) } ?? position
      position += run.size(defaults: defaults)
    }
    return Int(min(position, Int128(Int.max / 2)))
  }
}
