// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `TestRecording` is a recording of an invented GoPro, which can be divided into several files.
///
/// ## Purpose
///
/// Cameras start a new file after some minutes, and go on counting their readings. Here the whole
/// recording is known, so a test can compare it with what the app makes of the files.
public struct TestRecording {
  /// `date` is what the clock of the camera showed at the start.
  ///
  /// `ClockTime?`. A GoPro writes the same date into all files. `nil` if it writes none.
  public var date = ClockTime(year: 2024, month: 5, day: 12, hour: 10, minute: 30, second: 0)

  /// `model` is the name of the camera.
  ///
  /// `String`. As it is written into the header of the file.
  public var model = "HERO9 Black"

  /// `camera` tells which camera it was.
  ///
  /// `UInt8?`. Two cameras of the same model have different numbers. `nil` for a camera that does
  /// not write it.
  public var camera: UInt8? = 1

  /// `scene` tells what was filmed.
  ///
  /// `Int`. The pictures of another scene have other sizes. Two real files always differ in them.
  public var scene = 0

  /// `height` is how high the pictures are.
  ///
  /// `UInt16`. In pixels.
  public var height: UInt16 = 2160

  /// `sensors` are all sensors besides the exposure meter.
  ///
  /// `[TestStream]?`. Their times count from the start of the whole recording. `nil` for an old
  /// camera without telemetry, which has no exposure meter either.
  public var sensors: [TestStream]? = []

  /// `settings` is what the camera writes once about itself and the whole recording.
  ///
  /// `[UInt8]`. Entries of GPMF, as `gpmf(_:_:)` makes them.
  public var settings: [UInt8] = []

  /// `marks` are the moments when somebody pressed the button for highlights.
  ///
  /// `[UInt32]`. In milliseconds. Each file gets all of them, as a HERO5 writes them.
  public var marks: [UInt32] = []

  /// `pictureRate` is how many pictures there are in a second.
  ///
  /// `Int`. The exposure time of each picture is measured.
  public static let pictureRate = 10

  /// `init()` creates a recording of a HERO9.
  public init() {}

  /// `file(_:showing:)` writes one file of the recording.
  ///
  /// - Parameters:
  ///   - seconds: `Range<Int>`. The part of the recording that is in the file.
  ///   - parts: `[Range<UInt32>]`. What the file shows of itself, in milliseconds from its start.
  ///     Everything if this is empty. Programs that cut a video without encoding it again keep more
  ///     than they show.
  /// - Returns: `[UInt8]`. The whole file.
  public func file(_ seconds: Range<Int>, showing parts: [Range<UInt32>] = []) -> [UInt8] {
    var video = TestVideo()
    video.date = date
    var pictures = TestTrack.pictures(width: height / 9 * 16, height: height)
    pictures.edits = edits(for: parts, timescale: pictures.timescale)
    let numbers = seconds.lowerBound * Self.pictureRate..<seconds.upperBound * Self.pictureRate
    video.add(
      numbers.map { [UInt8](repeating: 0, count: ($0 * 37 + scene) % 101) },
      lasting: pictures.timescale / UInt32(Self.pictureRate), as: pictures)
    let mark = camera.map { [UInt8](repeating: $0, count: 16) }
    var details: [UInt8] = mark.map { .box("CAME", $0) } ?? []
    if !marks.isEmpty {
      details += .box("HMMT", ([UInt32(marks.count)] + marks).flatMap { [UInt8].number($0) })
    }
    if sensors != nil {
      details += .box(
        "GPMF",
        .gpmf("DEVC", holding: .gpmf("DVNM", "Global Settings"), .gpmf("MINF", model), settings))
      addTelemetry(of: seconds, showing: parts, to: &video)
    }
    video.details = .box("udta", details)
    return video.bytes
  }

  /// `addTelemetry(of:showing:to:)` writes what was measured into a video.
  ///
  /// - Parameters:
  ///   - seconds: `Range<Int>`. The part of the recording that is in the video.
  ///   - parts: `[Range<UInt32>]`. What the video shows of itself, in milliseconds from its start.
  ///     Everything if this is empty.
  ///   - video: `inout TestVideo`. Gets another track.
  public func addTelemetry(
    of seconds: Range<Int>, showing parts: [Range<UInt32>] = [], to video: inout TestVideo
  ) {
    var telemetry = TestTrack()
    telemetry.edits = edits(for: parts, timescale: telemetry.timescale)
    video.add(
      seconds.map { second in
        .gpmf(
          "DEVC", holding: .gpmf("DVID", "L", [UInt32(1)]), .gpmf("DVNM", model),
          ([exposures] + (sensors ?? [])).flatMap { $0.entry(second: second) })
      }, lasting: telemetry.timescale, as: telemetry)
  }

  /// `exposures` measures how long each picture was exposed.
  ///
  /// `TestStream`. As in all cameras with telemetry, it is read once for each picture.
  private var exposures: TestStream {
    var exposures = TestStream(rate: Double(Self.pictureRate)) { times in
      .gpmf("SHUT", "f", times.map { _ in Float(0.004).bitPattern })
    }
    exposures.clock = 0.0568
    return exposures
  }

  /// `edits(for:timescale:)` writes what a track shows of itself.
  ///
  /// - Parameters:
  ///   - parts: `[Range<UInt32>]`. In milliseconds.
  ///   - timescale: `UInt32`. How many parts the track divides a second into.
  /// - Returns: `[UInt8]`. The box `elst`. Nothing if everything is shown.
  private func edits(for parts: [Range<UInt32>], timescale: UInt32) -> [UInt8] {
    guard !parts.isEmpty else { return [] }
    return .table(
      "elst",
      [UInt32(parts.count)]
        + parts.flatMap { [UInt32($0.count), $0.lowerBound * timescale / 1000, 0x1_0000] })
  }
}
