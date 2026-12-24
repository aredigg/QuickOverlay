// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `TestTrack` writes the description of a track, as it is in the index of a video file.
///
/// ## Purpose
///
/// Tests need tracks of which every number is known, and tracks that are damaged in one place.
public struct TestTrack {
  /// `number` is what the file calls the track.
  ///
  /// `UInt32`. 1 if nothing else is chosen.
  public var number: UInt32 = 1

  /// `kind` tells what sort of content the track has.
  ///
  /// `FourCharacterCode`. Other data than pictures and sound if nothing else is chosen.
  public var kind: FourCharacterCode = "meta"

  /// `format` tells how the content is written.
  ///
  /// `FourCharacterCode`. The telemetry of a GoPro if nothing else is chosen.
  public var format: FourCharacterCode = "gpmd"

  /// `timescale` tells how many parts the track divides a second into.
  ///
  /// `UInt32`. 1000 if nothing else is chosen.
  public var timescale: UInt32 = 1000

  /// `length` is how long the track is.
  ///
  /// `UInt32`. In parts of a second.
  public var length: UInt32 = 0

  /// `edits` tells when the track is shown.
  ///
  /// `[UInt8]`. The box `elst`, or nothing.
  public var edits: [UInt8] = []

  /// `tables` tells where the samples are.
  ///
  /// `[UInt8]`. The boxes that follow after the format.
  public var tables: [UInt8] = []

  /// `init()` creates a track without samples.
  public init() {}

  /// `box` is the complete description.
  ///
  /// `[UInt8]`. The box `trak`, as a part of the box `moov`.
  public var box: [UInt8] {
    let times: [UInt8] = .table("mdhd", [0, 0, timescale, length, 0])
    let handler: [UInt8] = .table("hdlr", [0, kind.number, 0, 0, 0, 0])
    let formats: [UInt8] = .box("stsd", .number(UInt32(0)), .number(UInt32(1)), .box(format))
    return .box(
      "trak", .table("tkhd", [0, 0, number, 0, length]), edits.isEmpty ? [] : .box("edts", edits),
      .box("mdia", times, handler, .box("minf", .box("stbl", formats, tables))))
  }
}
