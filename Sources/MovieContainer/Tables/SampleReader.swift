// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `SampleReader` finds the samples of one track.
///
/// ## Purpose
///
/// Keeps only the bytes that describe the samples. They are read when somebody needs the samples,
/// because a long track has a million of them.
struct SampleReader {
  /// `time` tells how the track counts its time.
  ///
  /// `TimeHeader`. From the header of the track.
  let time: TimeHeader

  /// `tables` describes the samples that are listed in the index.
  ///
  /// `ByteView`. The content of the box `stbl`.
  let tables: ByteView

  /// `fragments` describes the samples that follow after them.
  ///
  /// `[TrackFragment]`. In the order of the file. Empty for most videos.
  let fragments: [TrackFragment]

  /// `fileSize` is the length of the file.
  ///
  /// `Int`. In bytes.
  let fileSize: Int

  /// `end` is when the last sample of the fragments ends.
  ///
  /// `TrackTime?`. `nil` if there are no fragments, because the header of the track is right then.
  var end: TrackTime? {
    guard !fragments.isEmpty else { return nil }
    var clock = Int128(time.length)
    var end = clock
    for fragment in fragments {
      end = max(end, fragment.advance(&clock))
    }
    return TrackTime(count: Int64(clamping: end), timescale: time.timescale)
  }

  /// `rate` is how many samples there are in a second.
  ///
  /// `FrameRate?`. `nil` if there are no samples.
  var rate: FrameRate? {
    var rhythm = Rhythm()
    if let table = tables.boxes()["stts"], let lengths = try? RunList(table) {
      lengths.add(to: &rhythm)
    }
    for fragment in fragments {
      fragment.add(to: &rhythm)
    }
    return rhythm.rate(timescale: time.timescale)
  }

  /// `samples(noting:)` finds all samples.
  ///
  /// - Parameter problems: `inout [FileError]`. What is wrong with the tables is added to it.
  /// - Returns: `[MovieSample]`. In the order in which they are decoded, up to the first fault, and
  ///   without those that are not in the file.
  func samples(noting problems: inout [FileError]) -> [MovieSample] {
    var list = SampleList(timescale: time.timescale, fileSize: fileSize)
    do {
      try addTables(to: &list)
      for fragment in fragments {
        try fragment.add(to: &list)
      }
    } catch {
      problems.append(error)
    }
    problems += list.isCutOff ? [.incomplete] : []
    return list.samples
  }

  /// `addTables(to:)` adds the samples from the index.
  ///
  /// - Parameter list: `inout SampleList`. Gets all samples up to the first fault.
  /// - Throws: `FileError`. `damaged` if a table is missing, shorter than it says, or shorter than
  ///   the others. In a file with fragments, tables can be missing.
  private func addTables(to list: inout SampleList) throws(FileError) {
    let boxes = tables.boxes()
    guard let size = boxes.first(where: { ["stsz", "stz2"].contains($0.type) }),
      let place = boxes.first(where: { ["stco", "co64"].contains($0.type) }),
      let rules = boxes["stsc"], let lengths = boxes["stts"]
    else {
      guard fragments.isEmpty else { return }
      throw tables.damage()
    }
    let sizes = try SampleSizes(size)
    var places = try SamplePlaces(groups: place, rules: rules)
    var durations = try RunList(lengths)
    var delays =
      try boxes["ctts"].map { (table) throws(FileError) in try RunList(table) }
      ?? RunList(repeating: 0)
    list.reserve(sizes.count)
    for index in 0..<sizes.count {
      guard let range = places.next(size: sizes[index]), let duration = durations.next(),
        let delay = delays.next(), list.add(range, duration: duration, delay: delay)
      else { throw size.content.damage(at: 8) }
    }
  }
}
