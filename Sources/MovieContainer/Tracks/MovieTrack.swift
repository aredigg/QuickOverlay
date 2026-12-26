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
public struct MovieTrack: Sendable {
  /// `number` is what the file calls this track.
  ///
  /// `UInt32`. Fragments and other tracks refer to it. Some programs give the same number to
  /// several tracks, and macOS plays such files too.
  public let number: UInt32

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

  /// `picture` tells how the pictures are shown, and how many there are in a second.
  ///
  /// `PictureFormat?`. `nil` for sound and other data, and for pictures that macOS cannot show.
  public let picture: PictureFormat?

  /// `length` is how long the track is, whether all of it is shown or not.
  ///
  /// `Duration`. Zero if the file does not tell.
  public let length: Duration

  /// `segments` tells when each part of the track is shown.
  ///
  /// `[TrackSegment]`. In the order in which they are shown. Mostly only one, for the whole track.
  public let segments: [TrackSegment]

  /// `reader` finds the samples.
  ///
  /// `SampleReader`. It keeps the bytes that describe them.
  private let reader: SampleReader

  /// `init(_:movie:fragments:fileSize:noting:)` reads the box `trak`.
  ///
  /// - Parameters:
  ///   - content: `ByteView`. The content of the box.
  ///   - movie: `TimeHeader`. How the video counts its time.
  ///   - fragments: `[UInt32: [TrackFragment]]`. Samples that were added after the index, by the
  ///     number of their track.
  ///   - fileSize: `Int`. The length of the file in bytes.
  ///   - problems: `inout [FileError]`. What is wrong inside is added to it, although the track can
  ///     be used.
  /// - Throws: `FileError`. `damaged` if something is missing without which the track has no use.
  init(
    _ content: ByteView, movie: TimeHeader, fragments: [UInt32: [TrackFragment]], fileSize: Int,
    noting problems: inout [FileError]
  ) throws(FileError) {
    let boxes = content.boxes(noting: &problems)
    let media = boxes["mdia"]?.boxes(noting: &problems) ?? []
    let details = media["minf"]?.boxes(noting: &problems) ?? []
    guard let header = boxes["tkhd"], let times = media["mdhd"], let handler = media["hdlr"],
      let tables = details["stbl"]
    else { throw content.damage() }
    let isLong = try header.number(at: 0, as: UInt8.self) == 1
    let edits = boxes["edts"]?.boxes(noting: &problems)["elst"]
    let formats = try tables.boxes(noting: &problems)["stsd"]?.rest(from: 8)
    let time = try TimeHeader(times)
    number = try header.number(at: isLong ? 20 : 12, as: UInt32.self)
    kind = try handler.code(at: 8)
    format = formats?.boxes(noting: &problems).first?.type
    reader = SampleReader(
      time: time, tables: tables, fragments: fragments[number] ?? [], fileSize: fileSize)
    picture =
      if kind == "vide", let formats {
        PictureFormat(formats, header: header, rate: reader.rate)
      } else {
        nil
      }

    let end = reader.end
    length = max(time.duration, end.map(TrackTime(nanoseconds: 0).duration) ?? .zero)
    segments = try EditList(edits, track: time, movie: movie, end: end).segments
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
    reader.samples(noting: &problems)
  }

  /// `moments()` tells when each sample starts.
  ///
  /// - Returns: `[TrackTime]`. In the order in which they are shown. Two are equal if the first one
  ///   has no length.
  func moments() -> [TrackTime] {
    var problems: [FileError] = []
    return samples(noting: &problems).map(\.time.lowerBound).sorted()
  }
}
