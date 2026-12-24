// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `MovieTrack` is one track of a video file, such as pictures, sound or telemetry.
///
/// ## Purpose
///
/// Tells what a track holds, where every piece of it is in the file, and when it is shown. Nothing
/// of the content is read.
public struct MovieTrack: Identifiable, Sendable {
  /// `id` is the number that the file uses for this track.
  ///
  /// `UInt32`. Different for each track in a file.
  public let id: UInt32

  /// `kind` tells what sort of content the track has.
  ///
  /// `FourCharacterCode`. Such as `vide` for pictures, `soun` for sound, `tmcd` for timecode, and
  /// `meta` for other data.
  public let kind: FourCharacterCode

  /// `format` tells how the content is written.
  ///
  /// `FourCharacterCode?`. Such as `hvc1` for HEVC, and `gpmd` for the telemetry of a GoPro. `nil`
  /// if the file does not tell. If there are several formats, this is the first one.
  public let format: FourCharacterCode?

  /// `segments` tells when each part of the track is shown.
  ///
  /// `[TrackSegment]`. In the order in which they are shown. Mostly only one, for the whole track.
  public let segments: [TrackSegment]

  /// `timescale` tells how many parts the track divides a second into.
  ///
  /// `UInt32`. Never zero.
  private let timescale: UInt32

  /// `tables` tells where the samples are, and how long each one is.
  ///
  /// `[Box]`. The content of the box `stbl`. It is read when somebody asks for the samples, because
  /// long tracks have a million of them.
  private let tables: [Box]

  /// `fileSize` is the length of the file.
  ///
  /// `Int`. In bytes.
  private let fileSize: Int

  /// `init(_:movie:fileSize:noting:)` reads the box `trak`.
  ///
  /// - Parameters:
  ///   - content: `ByteView`. The content of the box.
  ///   - movie: `TimeHeader`. How the video counts its time.
  ///   - fileSize: `Int`. The length of the file in bytes.
  ///   - problems: `inout [FileError]`. What is wrong inside is added to it, although the track can
  ///     be used.
  /// - Throws: `FileError`. `damaged` if something is missing without which the track has no use.
  init(
    _ content: ByteView, movie: TimeHeader, fileSize: Int, noting problems: inout [FileError]
  ) throws(FileError) {
    let boxes = content.boxes(noting: &problems)
    let media = boxes["mdia"]?.boxes(noting: &problems) ?? []
    let details = media["minf"]?.boxes(noting: &problems) ?? []
    guard let header = boxes["tkhd"], let times = media["mdhd"], let handler = media["hdlr"],
      let tables = details["stbl"]?.boxes(noting: &problems)
    else { throw content.damage() }
    let isLong = try header.number(at: 0, as: UInt8.self) == 1
    let time = try TimeHeader(times)
    let edits = boxes["edts"]?.boxes(noting: &problems)["elst"]
    id = try header.number(at: isLong ? 20 : 12, as: UInt32.self)
    kind = try handler.code(at: 8)
    format = try tables["stsd"]?.rest(from: 8).boxes(noting: &problems).first?.type
    segments = try EditList(edits, track: time, movie: movie).segments
    timescale = time.timescale
    self.tables = tables
    self.fileSize = fileSize
  }

  /// `samples(noting:)` finds all samples.
  ///
  /// This takes some milliseconds for the pictures of a long video. Do not use it for sound without
  /// compression, where every single value is a sample.
  ///
  /// - Parameter problems: `inout [FileError]`. What is wrong with the tables is added to it.
  /// - Returns: `[MovieSample]`. In the order in which they are decoded. Samples that are not in
  ///   the file are left out, for example because its end is missing.
  public func samples(noting problems: inout [FileError]) -> [MovieSample] {
    var samples: [MovieSample] = []
    var isCutOff = false
    do throws(FileError) {
      guard let size = tables.first(where: { ["stsz", "stz2"].contains($0.type) }),
        let place = tables.first(where: { ["stco", "co64"].contains($0.type) }),
        let rules = tables["stsc"], let lengths = tables["stts"]
      else { throw .damaged(position: tables.first?.content.position ?? 0) }
      let sizes = try SampleSizes(size)
      var places = try SamplePlaces(groups: place, rules: rules, fileSize: fileSize)
      var durations = try RunList(lengths)
      var delays =
        try tables["ctts"].map { (table) throws(FileError) in try RunList(table) }
        ?? RunList(repeating: 0)
      var decoding: Int64 = 0
      samples.reserveCapacity(sizes.count)
      for index in 0..<sizes.count {
        guard let range = places.next(size: sizes[index]), let duration = durations.next(),
          let delay = delays.next()
        else { throw size.content.damage(at: 8) }
        let start = decoding + Int64(Int32(bitPattern: delay))
        decoding += Int64(duration)
        guard let first = TrackTime(count: start, timescale: timescale),
          let last = TrackTime(count: start + Int64(duration), timescale: timescale)
        else { throw lengths.damage(at: 8) }
        if range.upperBound <= fileSize {
          samples.append(MovieSample(range: range, time: first..<last))
        } else {
          isCutOff = true
        }
      }
    } catch {
      problems.append(error)
    }
    problems += isCutOff ? [.incomplete] : []
    return samples
  }
}
