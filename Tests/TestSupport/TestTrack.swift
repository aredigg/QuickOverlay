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

  /// `shape` tells how the pictures are turned, and how large they are shown.
  ///
  /// `[UInt32]`. Nine numbers for the turn, then width and height. Nothing if the file does not
  /// tell.
  public var shape: [UInt32] = []

  /// `extras` holds other boxes of the track.
  ///
  /// `[UInt8]`. They follow after its header.
  public var extras: [UInt8] = []

  /// `entry` holds the details of the format.
  ///
  /// `[UInt8]`. For pictures, the size of a stored one is at the 25th byte.
  public var entry: [UInt8] = []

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

  /// `pictures(width:height:)` creates a track for pictures, with everything that macOS wants to
  /// know about them.
  ///
  /// - Parameters:
  ///   - width: `UInt16`. In pixels.
  ///   - height: `UInt16`. In pixels.
  /// - Returns: `TestTrack`. Without samples. It has 30,000 parts for each second.
  public static func pictures(width: UInt16, height: UInt16) -> TestTrack {
    let one: UInt32 = 0x1_0000
    var track = TestTrack()
    track.kind = "vide"
    track.format = "hvc1"
    track.timescale = 30_000
    track.shape = [
      one, 0, 0, 0, one, 0, 0, 0, 0x4000_0000, UInt32(width) * one, UInt32(height) * one,
    ]
    track.entry =
      .number(UInt64(1)) + [UInt8](repeating: 0, count: 16) + .number(width) + .number(height)
      + [UInt8](repeating: 0, count: 46) + .number(UInt16(24)) + .number(Int16(-1))
    return track
  }

  /// `box` is the complete description.
  ///
  /// `[UInt8]`. The box `trak`, as a part of the box `moov`.
  public var box: [UInt8] {
    let times: [UInt8] = .table("mdhd", [0, 0, timescale, length, 0])
    let handler: [UInt8] = .table("hdlr", [0, kind.number, 0, 0, 0, 0])
    let formats: [UInt8] = .box("stsd", .number(UInt64(1)), .box(format, entry))
    let shape = self.shape.isEmpty ? [] : [0, 0, 0, 0] + self.shape
    let media: [UInt8] = kind == "vide" ? .table("vmhd", flags: 1, [0, 0]) : []
    return .box(
      "trak", .table("tkhd", [0, 0, number, 0, length] + shape), extras,
      edits.isEmpty ? [] : .box("edts", edits),
      .box("mdia", times, handler, .box("minf", media, .box("stbl", formats, tables))))
  }
}
