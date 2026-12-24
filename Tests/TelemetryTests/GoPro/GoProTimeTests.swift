// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation
import TestSupport
import Testing

@testable import Telemetry

/// `GoProTimeTests` guards that every reading is shown at the moment when it was made.
///
/// Every invented reading holds its own time, so the calculated times are compared with the truth.
@Suite struct GoProTimeTests {
  /// `heat` is a sensor that is read 25 times in a second.
  ///
  /// `TestStream`. Starts together with the video.
  private let heat = Self.sensor("HEAT", rate: 25)

  /// `sensor(_:rate:)` creates a sensor that records the time.
  ///
  /// - Parameters:
  ///   - key: `FourCharacterCode`. The name of its entries.
  ///   - rate: `Double`. How many readings it makes in a second.
  /// - Returns: `TestStream`. Its readings are numbers of seconds.
  private static func sensor(_ key: FourCharacterCode, rate: Double) -> TestStream {
    TestStream(rate: rate) { entry(key, $0) }
  }

  /// `entry(_:_:)` writes readings that hold their own time.
  ///
  /// - Parameters:
  ///   - key: `FourCharacterCode`. The name of the entry.
  ///   - times: `[Double]`. In seconds.
  /// - Returns: `[UInt8]`. The entry.
  private static func entry(_ key: FourCharacterCode, _ times: [Double]) -> [UInt8] {
    .gpmf(key, "d", times.map(\.bitPattern))
  }

  /// `stream(_:total:from:count:)` writes 25 readings in a second, or as many as the test needs.
  ///
  /// - Parameters:
  ///   - explanations: `[UInt8]`. Entries before the readings.
  ///   - total: `Int?`. The number of readings since the start. `nil` to leave it out.
  ///   - start: `Double`. When the first reading was made. In seconds.
  ///   - count: `Int`. How many readings there are.
  /// - Returns: `[UInt8]`. The entry `STRM`.
  private func stream(
    _ explanations: [UInt8] = [], total: Int?, from start: Double, count: Int = 25
  ) -> [UInt8] {
    let counted: [UInt8] = total.map { .gpmf("TSMP", "L", [UInt32($0)]) } ?? []
    let times = (0..<count).map { start + Double($0) / Double(count) }
    return .gpmf("STRM", holding: counted, explanations, Self.entry("HEAT", times))
  }

  /// `recording(_:)` opens a video.
  ///
  /// - Parameter seconds: `[[UInt8]]`. The streams of each second.
  /// - Returns: `GoProRecording`. What the app finds in it.
  /// - Throws: `any Error`. If the video cannot be opened.
  private func recording(_ seconds: [[UInt8]]) async throws -> GoProRecording {
    var video = TestVideo()
    video.add(seconds.map { .gpmf("DEVC", holding: $0) }, lasting: 1000, as: TestTrack())
    return try await GoProRecording(MovieFile(MemoryFile(video.bytes)))
  }

  /// `readings(_:of:)` reads a sensor, and expects no damage.
  ///
  /// - Parameters:
  ///   - key: `FourCharacterCode`. The name of its entries.
  ///   - recording: `GoProRecording`. The recording.
  /// - Returns: `GoProReadings`. All values with their times.
  /// - Throws: `ExpectationFailedError`. If the sensor was not found.
  private func readings(
    _ key: FourCharacterCode, of recording: GoProRecording
  ) throws -> GoProReadings {
    var problems = recording.problems
    let readings = try #require(recording.streams.first { $0.key == key })
      .readings(noting: &problems)
    #expect(problems == [])
    return readings
  }

  /// `error(of:)` compares the calculated times with those that the sensor recorded.
  ///
  /// - Parameter readings: `GoProReadings`. The first column holds the true times in seconds.
  /// - Returns: `Double`. The largest difference in seconds. Infinite if there are no readings, or
  ///   if they are not in order.
  private func error(of readings: GoProReadings) -> Double {
    guard SampleTimes(readings.times) != nil, let truth = readings.columns.first?.values,
      truth.count == readings.times.count
    else { return .infinity }
    return zip(readings.times, truth).map { abs(seconds($0) - $1) }.max() ?? .infinity
  }

  /// `seconds(_:)` turns a moment into a number.
  ///
  /// - Parameter time: `SourceTime`. The moment.
  /// - Returns: `Double`. In seconds from the start of the telemetry.
  private func seconds(_ time: SourceTime) -> Double { Double(time.nanoseconds) / 1e9 }

  /// `rateIsMeasured()` fails if the app believes in a round rate, or if readings jump because the
  /// camera stores another number of them every second.
  @Test func rateIsMeasured() async throws {
    var sensor = Self.sensor("ACCL", rate: 197.3)
    sensor.delays = [0, 0.02, -0.02]
    let recording = try await recording((0..<120).map(sensor.entry))
    let rate = try #require(recording.streams.first?.rate)
    #expect(abs(rate - 197.3) < 0.5)
    let readings = try readings("ACCL", of: recording)
    #expect(error(of: readings) < 0.01)
    let steps = zip(readings.times, readings.times.dropFirst()).map { seconds($1) - seconds($0) }
    #expect(steps.allSatisfy { abs($0 * 197.3 - 1) < 0.01 })
  }

  /// `shortVideosKeepTheirRate()` fails if a video of half a second is believed to last a whole
  /// one.
  @Test func shortVideosKeepTheirRate() async throws {
    var video = TestVideo()
    let sensor = stream(total: 100, from: 0, count: 100)
    video.add([.gpmf("DEVC", holding: sensor)], lasting: 500, as: TestTrack())
    let recording = try await GoProRecording(MovieFile(MemoryFile(video.bytes)))
    #expect(recording.streams.first?.rate == 200)
  }

  /// `clockIsUsed()` fails if slow sensors are shown up to one reading too early, although the
  /// camera wrote when it read them.
  ///
  /// The clock and the numbers do not start at zero, as in the second chapter of a long recording.
  @Test func clockIsUsed() async throws {
    var exposure = Self.sensor("SHUT", rate: 25)
    var place = Self.sensor("GPS5", rate: 18.18)
    var light = Self.sensor("WBAL", rate: 25.0 / 3)
    (place.start, light.start) = (0.047, 0.081)
    (exposure.clock, place.clock, light.clock) = (2880.057, 2880.057, 2880.057)
    (exposure.first, place.first, light.first) = (72000, 52358, 24000)
    let recording = try await recording(
      (0..<40).map {
        light.entry(second: $0) + place.entry(second: $0) + exposure.entry(second: $0)
      })
    for key: FourCharacterCode in ["SHUT", "GPS5", "WBAL"] {
      #expect(try error(of: readings(key, of: recording)) < 0.001, "\(key)")
    }
  }

  /// `interruptionsStayWhereTheyAre()` fails if a short interruption, as when the camera loses its
  /// satellites, moves the readings of many seconds, although the camera wrote their exact time.
  @Test func interruptionsStayWhereTheyAre() async throws {
    var exposure = Self.sensor("SHUT", rate: 25)
    exposure.clock = 0.057
    let starts = (0..<40).map { Double($0) + ($0 < 20 ? 0 : 0.15) }
    let recording = try await recording(
      starts.enumerated().map { second, start in
        let stamp: [UInt8] = .gpmf("STMP", "J", [UInt64(((start + 0.057) * 1e6).rounded())])
        return exposure.entry(second: second)
          + stream(stamp, total: second * 25 + 25, from: start)
      })
    let times = try readings("HEAT", of: recording).times.map(seconds)
    #expect(starts.indices.allSatisfy { abs(times[$0 * 25] - starts[$0]) < 0.001 })
  }

  /// `joinedRecordingsAreFollowed()` fails if the readings of a second recording in the same file
  /// are calculated with the clock or the numbers of the first one.
  @Test func joinedRecordingsAreFollowed() async throws {
    func sensors(clock: Double) -> [TestStream] {
      var sensors = [Self.sensor("SHUT", rate: 25), Self.sensor("GPS5", rate: 18.18)]
      sensors[1].start = 0.05
      for index in sensors.indices { sensors[index].clock = clock }
      return sensors
    }
    let recordings = [sensors(clock: 0.06), sensors(clock: 700)]
    let recording = try await recording(
      recordings.flatMap { sensors in
        (0..<20).map { second in sensors.flatMap { $0.entry(second: second) } }
      })
    var readings = try readings("GPS5", of: recording)
    let second = try #require(readings.columns[0].values.dropFirst().firstIndex { $0 < 0.06 })
    for index in second..<readings.times.count { readings.columns[0].values[index] += 20 }
    #expect(error(of: readings) < 0.001)
  }

  /// `delayIsRemoved()` fails if results that took the camera some time are shown too late.
  @Test func delayIsRemoved() async throws {
    let recording = try await recording(
      (0..<10).map { second in
        stream(.gpmf("TIMO", "f", [Float(1.5).bitPattern]), total: nil, from: Double(second) - 1.5)
      })
    #expect(try error(of: readings("HEAT", of: recording)) < 0.001)
  }

  /// `damageDoesNotMoveOthers(isCounted:)` fails if a lost second moves everything after it.
  ///
  /// - Parameter isCounted: `Bool`. `true` if the camera writes how many readings there were.
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test(arguments: [true, false]) func damageDoesNotMoveOthers(isCounted: Bool) async throws {
    let recording = try await recording(
      (0..<20).map { second in
        guard second != 7 else { return .gpmf("STRM", holding: .gpmf("STNM", "Nothing")) }
        guard !isCounted else { return heat.entry(second: second) }
        return stream(total: nil, from: Double(second))
      })
    let readings = try readings("HEAT", of: recording)
    #expect(readings.times.count == 475 && error(of: readings) < 0.001)
  }

  /// `pausesStayPauses()` fails if readings are spread over a time in which the sensor was off.
  @Test func pausesStayPauses() async throws {
    let recording = try await recording(
      (0..<40).map { second in
        guard !(10..<30).contains(second) else { return [] }
        return stream(total: (second < 10 ? second + 1 : second - 19) * 25, from: Double(second))
      })
    #expect(try error(of: readings("HEAT", of: recording)) < 0.001)
  }

  /// `picturesKeepTheirLists()` fails if the faces of one picture are shown one after the other.
  @Test func picturesKeepTheirLists() async throws {
    let recording = try await recording(
      (0..<4).map { second in
        var pictures: [UInt8] = .gpmf("TSMP", "L", [UInt32(second * 4 + 4)])
        for (picture, faces) in [0, 2, 1, 3].enumerated() {
          let time = Double(second) + Double(picture) / 4
          pictures += Self.entry("FACE", [Double](repeating: time, count: faces))
        }
        return .gpmf("STRM", holding: pictures)
      })
    let readings = try readings("FACE", of: recording)
    #expect(readings.times.count == 24 && recording.streams.first?.rate == 4)
    #expect(
      zip(readings.times, readings.columns[0].values).allSatisfy { abs(seconds($0) - $1) < 1e-6 })
  }

  /// `unevenListsStayInTheirSecond()` fails if a list whose length depends on what the camera sees
  /// is taken for a sensor with a steady rate.
  @Test func unevenListsStayInTheirSecond() async throws {
    let counts = [30, 30, 30, 90, 90, 90, 90, 90, 2, 2, 2, 30, 30, 30, 30, 30, 30]
    var total = 0
    let recording = try await recording(
      counts.enumerated().map { second, count in
        total += count
        return stream(total: total, from: Double(second), count: count)
      })
    let readings = try readings("HEAT", of: recording)
    #expect(SampleTimes(readings.times) != nil)
    #expect(
      zip(readings.times, readings.columns[0].values).allSatisfy { abs(seconds($0) - $1) < 0.25 })
  }

  /// `singlePieceHasARate()` fails if a very short video has no times, or the wrong ones.
  @Test func singlePieceHasARate() async throws {
    let recording = try await recording([heat.entry(second: 0)])
    #expect(recording.streams.first?.rate == 25)
    #expect(try error(of: readings("HEAT", of: recording)) < 0.001)
  }

  /// `nothingHasNoRate()` fails if a sensor that recorded nothing seems to work.
  @Test func nothingHasNoRate() async throws {
    let recording = try await recording([.gpmf("STRM", holding: Self.entry("HEAT", []))])
    #expect(recording.streams.count == 1 && recording.streams[0].rate == nil)
    #expect(try readings("HEAT", of: recording).times.isEmpty)
  }

  /// `packedReadingsAreCounted()` fails if the length of the packing is taken for the number of
  /// readings.
  @Test func packedReadingsAreCounted() async throws {
    let packed: [UInt8] = [0x42, 1, 0, 5, 200, 1, 0xE3, 0xC5]
    let recording = try await recording(
      [[UInt8]](
        repeating: .gpmf("STRM", holding: .gpmf("DISP", "#", size: 1, packed)), count: 3))
    #expect(recording.streams.first?.rate == 5)
    let times = try readings("DISP", of: recording).times.map(seconds)
    #expect(times.count == 15)
    #expect(zip(times, times.indices).allSatisfy { abs($0 - Double($1) / 5) < 0.001 })
  }

  /// `orderIsKept(stamp:total:)` fails if a clock that is a little wrong puts readings before those
  /// that were made earlier, so that none of them could be found.
  ///
  /// - Parameters:
  ///   - stamp: `UInt64`. What the clock shows in the sixth second. In millionths of a second.
  ///   - total: `Int`. The number of readings up to there.
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test(arguments: [(3_557_000, 150), (4_557_000, 7), (4_057_000, 150)] as [(UInt64, Int)])
  func orderIsKept(stamp: UInt64, total: Int) async throws {
    var exposure = Self.sensor("SHUT", rate: 25)
    exposure.clock = 0.057
    let recording = try await recording(
      (0..<20).map { second in
        let time = second == 5 ? stamp : UInt64(second * 1_000_000 + 57_000)
        return exposure.entry(second: second)
          + stream(
            .gpmf("STMP", "J", [time]), total: second == 5 ? total : second * 25 + 25,
            from: Double(second))
      })
    #expect(try error(of: readings("HEAT", of: recording)) < 1)
  }

  /// `impossibleTotalsAreIgnored(total:)` fails if a damaged number of readings crashes the app.
  ///
  /// - Parameter total: `Int64`. Written instead of the number of readings since the start.
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test(arguments: [Int64.max - 511, .min, -1]) func impossibleTotalsAreIgnored(
    total: Int64
  ) async throws {
    let recording = try await recording(
      (0..<3).map { stream(.gpmf("TSMP", "j", [total]), total: nil, from: Double($0)) })
    #expect(try error(of: readings("HEAT", of: recording)) < 0.001)
  }

  /// `farthestMomentIsKept()` fails if a damaged table with times of several hundred years crashes
  /// the app.
  @Test func farthestMomentIsKept() {
    #expect(GoProRhythm.Beat(start: 9e9, interval: 1e9).time(of: 9).nanoseconds == .max)
    #expect(GoProRhythm.Beat(start: -9e10, interval: 1).time(of: 0).nanoseconds == .min)
  }

  /// `impossibleClocksAreIgnored(stamp:delay:total:)` fails if damaged numbers crash the app, move
  /// readings away from the video, or mix up their order.
  ///
  /// - Parameters:
  ///   - stamp: `UInt64`. What the clock shows in the damaged second.
  ///   - delay: `Float`. The delay in the damaged second.
  ///   - total: `UInt32`. The number of readings in the damaged second.
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test(
    arguments: [
      (UInt64.max, 0, 250), (0, .nan, 250), (0, -.infinity, 250), (0, 3e30, 250), (5_057_000, 0, 0),
      (5_057_000, 0, .max), (9_000_000, 0, 7),
    ] as [(UInt64, Float, UInt32)])
  func impossibleClocksAreIgnored(stamp: UInt64, delay: Float, total: UInt32) async throws {
    var exposure = Self.sensor("SHUT", rate: 25)
    exposure.clock = 0.057
    let recording = try await recording(
      (0..<20).map { second in
        let isDamaged = second == 5
        let clock: [UInt8] =
          .gpmf("STMP", "J", [isDamaged ? stamp : UInt64(second * 1_000_000 + 57_000)])
        let late: [UInt8] = .gpmf("TIMO", "f", [(isDamaged ? delay : 0).bitPattern])
        return exposure.entry(second: second)
          + stream(
            clock + late, total: isDamaged ? Int(total) : second * 25 + 25, from: Double(second))
      })
    #expect(try error(of: readings("HEAT", of: recording)) < 0.05)
  }
}
