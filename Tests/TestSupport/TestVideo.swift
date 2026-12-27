// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `TestVideo` writes a small video file.
///
/// ## Purpose
///
/// Tests need complete files in which every sample is known, also for telemetry, which macOS cannot
/// write.
public struct TestVideo {
  /// `date` is when the video was recorded.
  ///
  /// `ClockTime?`. Written in whole seconds. `nil` if the file does not tell.
  public var date: ClockTime?

  /// `details` tells more about the whole video.
  ///
  /// `[UInt8]`. Boxes that follow after the tracks, such as `udta`.
  public var details: [UInt8] = []

  /// `content` holds all samples.
  ///
  /// `[UInt8]`. The content of the box `mdat`.
  private var content: [UInt8] = []

  /// `tracks` holds the descriptions of the samples.
  ///
  /// `[TestTrack]`. In the order in which they were added.
  private var tracks: [TestTrack] = []

  /// `start` is what comes before the samples.
  ///
  /// `[UInt8]`. At least the box that every file starts with. It says that this is an MP4 file.
  private var start: [UInt8] = .box("ftyp", Array("mp41\0\0\0\0mp41".utf8))

  /// `film` holds the tracks that macOS has written.
  ///
  /// `[[UInt8]]`. The boxes `trak`. Their samples are in `start`.
  private var film: [[UInt8]] = []

  /// `init()` creates a video without tracks.
  public init() {}

  /// `init(continuing:)` creates a video with everything that is in a ``TestFilm``.
  ///
  /// More tracks can then be added. macOS itself cannot write telemetry.
  ///
  /// - Parameter film: `[UInt8]`. The whole file.
  public init(continuing film: [UInt8]) {
    let index = Self.boxes("moov", in: film[...]).last ?? []
    start = Array(film[..<index.startIndex])
    self.film = Self.boxes("trak", in: index.dropFirst(8)).map(Array.init)
  }

  /// `boxes(_:in:)` finds the boxes of one type.
  ///
  /// - Parameters:
  ///   - type: `String`. The type.
  ///   - bytes: `ArraySlice<UInt8>`. Boxes that follow each other.
  /// - Returns: `[ArraySlice<UInt8>]`. Each one with its length and type.
  private static func boxes(_ type: String, in bytes: ArraySlice<UInt8>) -> [ArraySlice<UInt8>] {
    var (rest, found) = (bytes, [ArraySlice<UInt8>]())
    while rest.count >= 8 {
      let length = max(8, rest.prefix(4).reduce(0) { $0 << 8 | Int($1) })
      if rest.dropFirst(4).prefix(4).elementsEqual(type.utf8) { found.append(rest.prefix(length)) }
      rest = rest.dropFirst(length)
    }
    return found
  }

  /// `add(_:lasting:as:)` adds a track.
  ///
  /// - Parameters:
  ///   - samples: `[[UInt8]]`. The bytes of each sample. All of them last equally long.
  ///   - duration: `UInt32`. How long each sample lasts, in the parts of a second that the track
  ///     uses.
  ///   - plan: `TestTrack`. Everything else about the track. Its number, its length and its tables
  ///     are filled in.
  public mutating func add(_ samples: [[UInt8]], lasting duration: UInt32, as plan: TestTrack) {
    let count = UInt32(samples.count)
    var places = [UInt32(start.count + 8 + content.count)]
    for sample in samples {
      places.append(places[places.count - 1] + UInt32(sample.count))
    }
    var track = plan
    track.number = UInt32(film.count + tracks.count + 1)
    track.length = count * duration
    track.tables =
      .table("stts", [1, count, duration]) + .table("stsc", [1, 1, 1, 1])
      + .table("stsz", [0, count] + samples.map { UInt32($0.count) })
      + .table("stco", [count] + places.dropLast())
    tracks.append(track)
    content += samples.joined()
  }

  /// `bytes` is the whole file.
  ///
  /// `[UInt8]`. The samples are before the index, as in the files of a camera.
  public var bytes: [UInt8] {
    let length = tracks.map { UInt64($0.length) * 1000 / UInt64($0.timescale) }.max() ?? 0
    let secondsFrom1904To1970: Int64 = 2_082_844_800
    let date = date.map { UInt32($0.nanoseconds / 1_000_000_000 + secondsFrom1904To1970) } ?? 0
    let header: [UInt8] = .table(
      "mvhd",
      [date, date, 1000, UInt32(length), 0x1_0000, 0x100_0000, 0, 0]
        + [0x1_0000, 0, 0, 0, 0x1_0000, 0, 0, 0, 0x4000_0000]
        + [0, 0, 0, 0, 0, 0, UInt32(film.count + tracks.count + 1)])
    return start + .box("mdat", content)
      + .box("moov", header, film.flatMap(\.self), tracks.flatMap(\.box), details)
  }
}
