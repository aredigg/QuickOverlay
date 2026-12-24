// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import OverlayFoundation
import TestSupport
import Testing

@testable import Telemetry

/// `GoProSatellitesTests` guards that places, speeds and dates are right, and that nothing is shown
/// that was not measured.
@Suite struct GoProSatellitesTests {
  /// `Values` is what was measured in one second of an invented recording.
  ///
  /// `[MeasurementKind: MeasurementValues]`. As the app returns it.
  private typealias Values = [MeasurementKind: MeasurementValues]

  /// `recording(_:)` opens a video.
  ///
  /// - Parameter seconds: `[[UInt8]]`. The devices of each second.
  /// - Returns: `GoProRecording`. What the app finds in it.
  /// - Throws: `any Error`. If the video cannot be opened.
  private func recording(_ seconds: [[UInt8]]) async throws -> GoProRecording {
    var video = TestVideo()
    video.add(seconds, lasting: 1000, as: TestTrack())
    return try await GoProRecording(MovieFile(MemoryFile(video.bytes)))
  }

  /// `simple(_:fix:dilution:date:)` writes a stream with the quality once a second.
  ///
  /// - Parameters:
  ///   - readings: `[[Int32]]`. Latitude, longitude, height and both speeds, as whole numbers.
  ///   - fix: `UInt32?`. The quality. `nil` to leave it out.
  ///   - dilution: `UInt16`. In hundredths.
  ///   - date: `String`. Year, month, day, hour, minute, second and thousandths.
  /// - Returns: `[UInt8]`. The entry `STRM`.
  private func simple(
    _ readings: [[Int32]], fix: UInt32?, dilution: UInt16 = 150,
    date: String = "240229235958.500"
  ) -> [UInt8] {
    let quality: [UInt8] = fix.map { .gpmf("GPSF", "L", [$0]) } ?? []
    return .gpmf(
      "STRM", holding: quality, .gpmf("GPSU", "U", size: 16, Array(date.utf8)),
      .gpmf("GPSP", "S", [dilution]),
      .gpmf("SCAL", "l", [Int32(10_000_000), 10_000_000, 1000, 1000, 100]),
      .gpmf("GPS5", "l", axes: 5, readings.flatMap(\.self)))
  }

  /// `complete(_:)` writes a stream with the quality in every reading.
  ///
  /// - Parameter readings: `[([Int32], dilution: UInt16, fix: UInt16)]`. Latitude, longitude,
  ///   height, both speeds, days and thousandths of a second, and the quality.
  /// - Returns: `[UInt8]`. The entry `STRM`.
  private func complete(_ readings: [([Int32], dilution: UInt16, fix: UInt16)]) -> [UInt8] {
    let bytes = readings.flatMap { numbers, dilution, fix -> [UInt8] in
      numbers.flatMap { [UInt8].number($0) } + [UInt8].number(dilution) + [UInt8].number(fix)
    }
    return .gpmf(
      "STRM", holding: .gpmf("TYPE", "lllllllSS"),
      .gpmf("SCAL", "l", [Int32(10_000_000), 10_000_000, 1000, 1000, 100, 1, 1000, 100, 1]),
      .gpmf("GPSA", "F", size: 4, Array("MSLV".utf8)), .gpmf("GPS9", "?", size: 32, bytes))
  }

  /// `device(_:_:)` writes one second of a device.
  ///
  /// - Parameters:
  ///   - number: `UInt32`. The number of the device.
  ///   - streams: `[UInt8]...`. The entries of its sensors.
  /// - Returns: `[UInt8]`. The entry `DEVC`.
  private func device(_ number: UInt32, _ streams: [UInt8]...) -> [UInt8] {
    .gpmf("DEVC", holding: .gpmf("DVID", "L", [number]), Array(streams.joined()))
  }

  /// `text(_:)` writes all measurements in a form that is easy to compare.
  ///
  /// - Parameter values: `Values`. What the app found.
  /// - Returns: `[MeasurementKind: [String]]`. For each reading the time in seconds, and the value.
  private func text(_ values: Values) -> [MeasurementKind: [String]] {
    func lines<Value>(_ series: SampleSeries<Value>, _ write: (Value) -> String) -> [String] {
      zip(series.times.moments, series.values).map {
        "\(Double($0.nanoseconds / 1_000_000) / 1000): \(write($1))"
      }
    }
    return values.mapValues { values in
      switch values {
      case .numbers(let series): lines(series) { "\($0)" }
      case .places(let series): lines(series) { "\($0.latitude) \($0.longitude)" }
      case .dates(let series): lines(series, date)
      case .fixes(let series): lines(series) { "\($0)" }
      default: []
      }
    }
  }

  /// `date(_:)` writes a date with exact thousandths of a second.
  ///
  /// - Parameter time: `ClockTime`. The date.
  /// - Returns: `String`. The date in UTC, a plus sign, and the thousandths.
  private func date(_ time: ClockTime) -> String {
    let (second, rest) = time.nanoseconds.quotientAndRemainder(dividingBy: 1_000_000_000)
    let whole = ClockTime(nanoseconds: second * 1_000_000_000)
    return "\(whole.date.formatted(.iso8601))+\(rest / 1_000_000)"
  }

  /// `onlyMeasuredValuesCount()` fails if the last known place is shown as if the camera was still
  /// there, if an assumed height is taken for a measured one, or if a value loses its unit.
  @Test func onlyMeasuredValuesCount() async throws {
    let place: [Int32] = [450_000_000, -1_205_000_000, 12_500, 8_250, 830]
    let later: [Int32] = [450_010_000, -1_205_000_000, 13_500, 9_250, 930]
    let recording = try await recording([
      device(1, simple([place, later], fix: 3)),
      device(1, simple([later, later], fix: 0, dilution: 9999, date: "240301000000.500")),
      device(1, simple([place, later], fix: 2, dilution: 612, date: "240301000001.500")),
    ])
    let stream = try #require(recording.streams.first)
    var problems = recording.problems
    let values = text(stream.measurements(noting: &problems))
    #expect(problems == [] && Set(values.keys) == Set(stream.kinds))
    #expect(
      values == [
        .place: [
          "0.0: 45.0 -120.5", "0.5: 45.001 -120.5", "2.0: 45.0 -120.5", "2.5: 45.001 -120.5",
        ],
        .ellipsoidHeight: ["0.0: 12.5", "0.5: 13.5"],
        .groundSpeed: ["0.0: 8.25", "0.5: 9.25", "2.0: 8.25", "2.5: 9.25"],
        .spaceSpeed: ["0.0: 8.3", "0.5: 9.3", "2.0: 8.3", "2.5: 9.3"],
        .satelliteTime: ["0.0: 2024-02-29T23:59:58Z+500", "2.0: 2024-03-01T00:00:01Z+500"],
        .satelliteFix: ["0.0: full", "1.0: none", "2.0: flat"],
        .dilution: ["0.0: 1.5", "2.0: 6.12"],
      ])
  }

  /// `everyReadingHasItsQuality()` fails if the newer form is read with the quality or the time of
  /// another reading, or if the older one is used although both were written.
  @Test func everyReadingHasItsQuality() async throws {
    let start: [Int32] = [450_000_000, 1_790_000_000, 100_000, 1000, 110]
    let old = simple([start], fix: 3)
    let new = complete([
      (start + [8298, 48_576_899], 179, 3), (start + [8298, 48_577_001], 9999, 0),
      (start + [8298, 86_399_999], 250, 2), (start + [-1, 0], 250, 3),
    ])
    let recording = try await recording([device(1, old, new) + device(2, old)])
    #expect(recording.streams.map(\.key) == ["GPS5", "GPS9", "GPS5"])
    #expect(recording.streams.map(\.kinds.isEmpty) == [true, false, false])
    var problems = recording.problems
    #expect(recording.streams[0].measurements(noting: &problems).isEmpty)
    #expect(recording.streams[0].readings(noting: &problems).times.count == 1)
    let values = text(recording.streams[1].measurements(noting: &problems))
    #expect(problems == [] && Set(values.keys) == Set(recording.streams[1].kinds))
    #expect(values[.place] == ["0.0: 45.0 179.0", "0.5: 45.0 179.0", "0.75: 45.0 179.0"])
    #expect(values[.height] == ["0.0: 100.0", "0.75: 100.0"])
    #expect(values[.satelliteFix] == ["0.0: full", "0.25: none", "0.5: flat", "0.75: full"])
    #expect(values[.dilution] == ["0.0: 1.79", "0.5: 2.5", "0.75: 2.5"])
    #expect(
      values[.satelliteTime] == [
        "0.0: 2022-09-20T13:29:36Z+899", "0.5: 2022-09-20T23:59:59Z+999",
      ])
  }

  /// `impossiblePlacesAreLeftOut()` fails if a route jumps to the Gulf of Guinea, where latitude
  /// and longitude are zero, or if a place that cannot exist is shown.
  ///
  /// This camera does not tell whether it knew its place.
  @Test func impossiblePlacesAreLeftOut() async throws {
    let recording = try await recording([
      device(
        1,
        simple(
          [
            [0, 0, 5, 5, 5], [0, 70_000_000, 5, 5, 5], [910_000_000, 0, 5, 5, 5],
            [-10_000_000, 0, 5, 5, 5],
          ],
          fix: nil))
    ])
    var problems = recording.problems
    let values = text(recording.streams[0].measurements(noting: &problems))
    #expect(values[.place] == ["0.25: 0.0 7.0", "0.75: -1.0 0.0"])
    #expect(values[.groundSpeed]?.count == 2 && values[.ellipsoidHeight]?.count == 2)
    #expect(values[.satelliteFix] == nil)
  }

  /// `otherColumnsAreRefused()` fails if a stream that is not what its name promises crashes the
  /// app, or gives wrong places without a word.
  @Test func otherColumnsAreRefused() async throws {
    let short: [UInt8] = .gpmf("STRM", holding: .gpmf("GPS5", "l", axes: 3, [Int32(1), 2, 3]))
    let old: [UInt8] = .gpmf("STRM", holding: .gpmf("GPS9", "l", axes: 5, [Int32(1), 2, 3, 4, 5]))
    let recording = try await recording([device(1, short) + device(2, old)])
    for stream in recording.streams {
      var problems: [FileError] = []
      #expect(stream.measurements(noting: &problems).isEmpty && problems.count == 1)
    }
  }
}
