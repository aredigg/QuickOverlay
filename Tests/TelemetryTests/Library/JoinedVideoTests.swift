// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation
import Synchronization
import System
import Telemetry
import TestSupport
import Testing

/// `JoinedVideoTests` guards that a recording in several files is measured as if it was in one, and
/// that everything fits the pictures.
@Suite struct JoinedVideoTests {
  /// `Values` is everything that was measured in a recording.
  ///
  /// `[MeasurementKind: MeasurementValues]`. As the app returns it.
  private typealias Values = [MeasurementKind: MeasurementValues]

  /// `join(_:)` opens files, and puts them together.
  ///
  /// - Parameter files: `[[UInt8]]`. The content of each file, in the order of the recording.
  /// - Returns: `JoinedVideo`. The whole recording.
  /// - Throws: `MovieError`. If an invented video is damaged.
  private func join(_ files: [[UInt8]]) async throws -> JoinedVideo {
    var videos: [RecordedVideo] = []
    for file in files { videos.append(try await RecordedVideo(MemoryFile(file))) }
    return JoinedVideo(videos)
  }

  /// `measure(_:)` reads everything that was measured in some files.
  ///
  /// - Parameter files: `[[UInt8]]`. The content of each file, in the order of the recording.
  /// - Returns: `Values`. All measurements of the whole recording.
  /// - Throws: `any Error`. If an invented video is damaged.
  private func measure(_ files: [[UInt8]]) async throws -> Values {
    let found = try await join(files).measurements(of: Set(MeasurementKind.allCases))
    #expect(found.problems == [])
    return found.values
  }

  /// `text(_:at:)` writes what a measurement shows at a moment.
  ///
  /// - Parameters:
  ///   - values: `MeasurementValues?`. The measurement.
  ///   - moment: `SourceTime`. The moment.
  /// - Returns: `String?`. The value in a form that can be compared. Numbers are rounded, because
  ///   the last digits depend on the way in which they are calculated. `nil` if there is none.
  private func text(_ values: MeasurementValues?, at moment: SourceTime) -> String? {
    switch values {
    case .numbers(let series): series.value(at: moment).map { "\(Float($0))" }
    case .places(let series): series.value(at: moment).map { "\($0)" }
    case .dates(let series): series.value(at: moment).map { "\($0)" }
    case .vectors(let series): series.value(at: moment).map { "\($0)" }
    case .orientations(let series): series.value(at: moment).map { "\($0.rotation)" }
    case .fixes(let series): series.reading(at: moment).map { "\($0)" }
    case .states(let series): series.reading(at: moment).map { "\($0)" }
    case .faces(let series): series.reading(at: moment).map { "\($0)" }
    case .hues(let series): series.reading(at: moment).map { "\($0)" }
    case .scenes(let series):
      series.reading(at: moment).map { "\($0.sorted { $0.key.rawValue < $1.key.rawValue })" }
    case nil: nil
    }
  }

  /// `everyCameraKeepsItsMeasurements()` fails if anything that a camera has measured is lost or
  /// changed, because its video is a part of a longer one.
  ///
  /// These three real cameras have every type of measurement together. One of them measures some
  /// things that the others do not.
  @Test func everyCameraKeepsItsMeasurements() async throws {
    let samples = [GoProSampleTests.Sample.hero7, .hero8, .maxAllAround]
    let files = try samples.map { sample in
      var pieces: [[UInt8]] = []
      var rest = try sample.bytes()[...]
      while rest.count >= 8 {
        let header = Array(rest.prefix(8)).map(Int.init)
        let length = (8 + header[5] * (header[6] * 256 + header[7]) + 3) / 4 * 4
        pieces.append(Array(rest.prefix(length)))
        rest = rest.dropFirst(length)
      }
      var video = TestVideo()
      video.add(pieces.map { _ in [0] }, lasting: 30_000, as: .pictures(width: 1920, height: 1080))
      video.add(pieces, lasting: 1000, as: TestTrack())
      return video.bytes
    }
    let joined = try await measure(files)
    var types: Set<String> = []
    for (number, file) in files.enumerated() {
      for (kind, values) in try await measure([file]) {
        types.formUnion(Mirror(reflecting: values).children.compactMap(\.label))
        for step in 10...110 {
          let moment = SourceTime(nanoseconds: Int64(step) * 25_000_000)
          guard let expected = text(values, at: moment) else { continue }
          let found = text(joined[kind], at: moment.advanced(by: .seconds(3 * number)))
          #expect(found == expected, "\(samples[number]) \(kind)")
        }
      }
    }
    #expect(types.count == 10, "\(types.sorted())")
  }

  /// `aMomentHasTheSameValues(parts:)` fails if a value that is read for one moment differs from
  /// that in the whole recording, above all where one file ends and the next one starts, or where
  /// something was cut out.
  ///
  /// - Parameter parts: `[Range<UInt32>]`. What each file shows, in milliseconds. Empty for
  ///   everything.
  /// - Throws: `any Error`. If an invented video is damaged.
  @Test(arguments: [[], [500..<1700, 2600..<3900]] as [[Range<UInt32>]])
  func aMomentHasTheSameValues(parts: [Range<UInt32>]) async throws {
    var fast = sensor(rate: 197.3) { .gpmf("YAVG", "B", $0.map { UInt8($0 * 20) }) }
    fast.delays = [0, 0.09, -0.12]
    var recording = TestRecording()
    recording.sensors = [clock, halves, fast, .speed]
    let video = try await join([0..<4, 4..<8, 8..<12].map { recording.file($0, showing: parts) })
    let kinds = Set(MeasurementKind.allCases)
    let whole = try await video.measurements(of: kinds).values
    var count = 0
    for step in 0..<Int(video.length / .milliseconds(50)) {
      let moment = VideoTime(nanoseconds: Int64(step) * 50_000_000)
      let near = try await video.measurements(of: kinds, around: moment)
      for (kind, values) in whole {
        let expected = text(values, at: SourceTime(moment))
        #expect(text(near[kind], at: SourceTime(moment)) == expected, "\(kind) at \(step)")
        count += expected == nil ? 0 : 1
      }
      guard case .numbers(let readings)? = near[.brightness] else { continue }
      #expect(readings.values.count < 1400)
    }
    #expect(count > 1200, "\(count)")
  }

  /// `clock` is a sensor that measures the time.
  ///
  /// `TestStream`. As a camera writes how sensitive it is to light. Its rate is that of a satellite
  /// receiver.
  private var clock: TestStream {
    sensor(rate: 18.169) { .gpmf("ISOE", "d", $0.map(\.bitPattern)) }
  }

  /// `halves` is a sensor that tells if it is the second half of a second.
  ///
  /// `TestStream`. As a camera writes if it filters the noise of the wind.
  private var halves: TestStream {
    sensor(rate: 10) { times in
      let states = times.map { UInt8($0.truncatingRemainder(dividingBy: 1) * 2) }
      return .gpmf("WNDM", "B", axes: 2, states.flatMap { [$0, 50] })
    }
  }

  /// `sensor(rate:write:)` creates a sensor of a new camera, which writes the time of its readings.
  ///
  /// - Parameters:
  ///   - rate: `Double`. How many readings it makes in a second.
  ///   - write: `([Double]) -> [UInt8]`. Writes the readings of the given times.
  /// - Returns: `TestStream`. The sensor.
  private func sensor(rate: Double, write: @escaping ([Double]) -> [UInt8]) -> TestStream {
    var sensor = TestStream(rate: rate, write: write)
    sensor.clock = 0.0568
    return sensor
  }

  /// `readingsOnTheWrongSideAreKept()` fails if values disappear for a moment where one file ends
  /// and the next one starts, or if they are there twice.
  ///
  /// A camera never stores its readings exactly in time. Here the first file has some that belong
  /// to the time of the second one, and the third file has some from before its start.
  @Test func readingsOnTheWrongSideAreKept() async throws {
    var fast = sensor(rate: 197.3) { .gpmf("YAVG", "B", $0.map { UInt8($0 * 20) }) }
    fast.delays = [0, 0.09, -0.12]
    var recording = TestRecording()
    recording.sensors = [clock, halves, fast]
    let whole = try await measure([recording.file(0..<12)])
    let parts = try await measure([0..<4, 4..<8, 8..<12].map { recording.file($0) })
    for kind in [MeasurementKind.sensitivity, .windNoise, .brightness] {
      guard case .numbers(let expected)? = whole[kind], case .numbers(let found)? = parts[kind]
      else {
        Issue.record("The readings were not found.")
        continue
      }
      #expect(found.values == expected.values && expected.values.count >= 120)
      let differences = zip(found.times.moments, expected.times.moments).map { $0.duration(to: $1) }
      #expect(differences.allSatisfy { (.milliseconds(-1) ... .milliseconds(1)).contains($0) })
    }
    guard case .states(let expected)? = whole[.windFilter],
      case .states(let found)? = parts[.windFilter]
    else { return }
    #expect(found.values == expected.values)
  }

  /// `everyFileShowsItsOwnReadings(delay:_:)` fails if readings that a file has after its last
  /// picture hide those of the next file, or if the values do not jump together with the pictures.
  ///
  /// This happens if somebody joins two recordings. If the second one starts to measure late, the
  /// readings of the first one are the best that is known until then. The first one does not count
  /// as cut, because only two hundredths of a second are missing.
  ///
  /// - Parameters:
  ///   - delay: `Double`. How long after its start the second file has its first reading. In
  ///     seconds. Negative if it has some from before.
  ///   - expected: `[(moment: Double, value: Double)]`. What should be shown. Each file shows the
  ///     time of its own recording. The second file starts there after ten seconds.
  /// - Throws: `any Error`. If an invented video is damaged.
  @Test(
    arguments: [
      (0.15, [(3.9, 3.9), (4.08, 4.08), (4.2, 10.22), (5.98, 12)]),
      (-0.05, [(3.9, 3.9), (3.979, 3.979), (3.981, 10.001), (5.98, 12)]),
    ] as [(Double, [(Double, Double)])])
  func everyFileShowsItsOwnReadings(
    delay: Double, _ expected: [(moment: Double, value: Double)]
  ) async throws {
    var (first, second) = (TestRecording(), TestRecording())
    var (long, other) = (clock, clock)
    long.delays = [0.3]
    other.delays = [delay]
    first.sensors = [long]
    second.sensors = [other]
    let found = try await measure([first.file(0..<4, showing: [0..<3980]), second.file(10..<13)])
    guard case .numbers(let times)? = found[.sensitivity] else {
      Issue.record("The readings were not found.")
      return
    }
    for (moment, value) in expected {
      let shown = times.value(at: SourceTime(nanoseconds: Int64(moment * 1e9)))
      #expect(abs((shown ?? .infinity) - value) < 0.005, "\(moment)")
    }
  }

  /// `cutFilesShowWhatWasMeasuredThen(_:)` fails if the telemetry of a cut video does not fit its
  /// pictures, or if something is left that was cut away, such as the highest speed.
  ///
  /// Every thousandth of a second is compared with the truth. Where a file starts with its first
  /// piece, nothing is known until the first reading.
  ///
  /// - Parameter files: `[(seconds: Range<Int>, parts: [Range<UInt32>])]`. What was recorded into
  ///   each file, and what it still shows, in thousandths of a second from its start.
  /// - Throws: `any Error`. If an invented video is damaged.
  @Test(
    arguments: [
      [(0..<4, [1500..<3250])], [(0..<4, [0..<1750])],
      [(0..<4, [500..<2250]), (4..<8, [1250..<2000, 3000..<3500, 250..<750]), (8..<11, [])],
      [(0..<4, []), (4..<9, [1700..<4999]), (0..<4, [2000..<4000, 0..<1000])],
    ] as [[(Range<Int>, [Range<UInt32>])]])
  func cutFilesShowWhatWasMeasuredThen(
    _ files: [(seconds: Range<Int>, parts: [Range<UInt32>])]
  ) async throws {
    var recording = TestRecording()
    recording.sensors = [clock, halves]
    let video = try await join(files.map { recording.file($0.seconds, showing: $0.parts) })
    let values = try await video.measurements(of: [.sensitivity, .windFilter]).values
    guard case .numbers(let times)? = values[.sensitivity],
      case .states(let halves)? = values[.windFilter]
    else {
      Issue.record("The readings were not found.")
      return
    }
    var shown: Int64 = 0
    for (seconds, parts) in files {
      for part in parts.isEmpty ? [0..<UInt32(seconds.count * 1000)] : parts {
        for millisecond in part {
          let truth = Double(seconds.lowerBound) + Double(millisecond) / 1000
          let moment = SourceTime(nanoseconds: shown * 1_000_000)
          shown += 1
          let reading = (truth * 10).rounded(.down) / 10
          if truth - reading > 0.0015 {
            let isSecondHalf = reading.truncatingRemainder(dividingBy: 1) >= 0.5
            #expect(halves.reading(at: moment) == isSecondHalf, "\(truth)")
          }
          let interval = 1 / clock.rate
          let isUnknown =
            part.lowerBound == 0 && Double(millisecond) / 1000 < interval
            || Double(seconds.upperBound) - truth <= interval
          if !isUnknown {
            #expect(abs((times.value(at: moment) ?? .infinity) - truth) < 0.001, "\(truth)")
          }
        }
      }
    }
    #expect(video.length == .milliseconds(shown))
    let start = SourceTime(nanoseconds: 0)
    #expect(
      times.times.moments.allSatisfy { (.zero..<video.length).contains(start.duration(to: $0)) })
  }

  /// `aFileStartsWhenThePicturesEnd()` fails if telemetry or sound that is a little longer than the
  /// pictures moves everything after it, or if it is still shown when the next file has started.
  @Test func aFileStartsWhenThePicturesEnd() async throws {
    let pieces = (0..<2).map { [UInt8].gpmf("DEVC", holding: clock.entry(second: $0)) }
    var video = TestVideo()
    video.add([[1], [2], [3]], lasting: 15_000, as: .pictures(width: 1920, height: 1080))
    video.add(pieces, lasting: 1000, as: TestTrack())
    var blind = TestVideo()
    blind.add(pieces, lasting: 1000, as: TestTrack())
    let joined = try await join([video.bytes, video.bytes, blind.bytes])
    #expect(joined.parts.map(\.start.nanoseconds) == [0, 1_500_000_000, 3_000_000_000])
    #expect(joined.length == .seconds(5))
    guard
      case .numbers(let times)? = try await joined.measurements(of: [.sensitivity]).values.first?
        .value
    else {
      Issue.record("The readings were not found.")
      return
    }
    for (moment, expected) in [(1.4, 1.4), (1.75, 0.25), (3.5, 0.5)] {
      let value = times.value(at: SourceTime(nanoseconds: Int64(moment * 1e9)))
      #expect(abs((value ?? .infinity) - expected) < 0.1, "\(moment)")
    }
  }

  /// `everyPictureHasItsPlaceInTheRecording()` fails if a picture of a later file is expected at
  /// the time that it has in its own file, or if a file without pictures disturbs the others.
  @Test func everyPictureHasItsPlaceInTheRecording() async throws {
    let files = [(count: 3, length: 15_000), (0, 0), (2, 10_000)].map { count, length in
      var video = TestVideo()
      video.add([[0]], lasting: 1000, as: TestTrack())
      if count > 0 {
        let pictures = (0..<count).map { [UInt8($0)] }
        video.add(pictures, lasting: UInt32(length), as: .pictures(width: 1920, height: 1080))
      }
      return video.bytes
    }
    let times = try #require(try await join(files).pictureTimes())
    let expected: [Int64] = [0, 500, 1000, 2500, 2833, 3167]
    let found = times.starts + [times.end]
    #expect(found.map { ($0.nanoseconds + 500_000) / 1_000_000 } == expected)
    #expect(try await join([files[1]]).pictureTimes() == nil)
  }

  /// `onlyThePicturesOfAPeriodAreRead(_:expected:)` fails if a disk is asked for other pictures
  /// than those that a player needs in a period.
  ///
  /// The first file has five pictures. The first one is cut off, and also a part of the second one.
  /// A player needs them nevertheless, to decode the others. But it never needs the last one, which
  /// is cut off too. The second file has no pictures, and the third one has four. All of them last
  /// for half a second.
  ///
  /// - Parameters:
  ///   - period: `Range<Int64>`. In thousandths of a second from the start of the recording.
  ///   - expected: `[[Int]]`. The pictures that must be read of the first and the third file.
  /// - Throws: `any Error`. If an invented video is damaged.
  @Test(
    arguments: [
      (400..<900, [[2], []]), (-2000..<100, [[0, 1], []]), (0..<4300, [[2, 3], [0, 1, 2, 3]]),
      (1300..<2300, [[], []]), (850..<2850, [[3], [0, 1]]), (4300..<9000, [[], []]),
    ] as [(Range<Int64>, [[Int]])])
  func onlyThePicturesOfAPeriodAreRead(_ period: Range<Int64>, expected: [[Int]]) async throws {
    var cut = TestTrack.pictures(width: 1920, height: 1080)
    cut.edits = .table("elst", [1, 1300, 18_000, 0x1_0000])
    let files = [(count: 5, track: cut), (0, cut), (4, .pictures(width: 1920, height: 1080))].map {
      count, track in
      var video = TestVideo()
      video.add([[0]], lasting: 1000, as: TestTrack())
      if count > 0 { video.add((0..<count).map { [0, UInt8($0)] }, lasting: 15_000, as: track) }
      return MemoryFile(video.bytes)
    }
    var videos: [RecordedVideo] = []
    for file in files { videos.append(try await RecordedVideo(file)) }
    let video = JoinedVideo(videos)
    #expect(video.parts.map(\.start.nanoseconds) == [0, 1_300_000_000, 2_300_000_000])
    let before = files.map(\.reads.count)
    let (start, end) = (period.lowerBound * 1_000_000, period.upperBound * 1_000_000)
    try await video.checkPictures(
      during: VideoTime(nanoseconds: start)..<VideoTime(nanoseconds: end))
    let reads = zip(files, before).map { Array($0.reads.dropFirst($1)) }
    #expect(reads[1].isEmpty)
    for (file, expected) in zip([0, 2], expected) {
      var problems: [FileError] = []
      let places = videos[file].pictures?.samples(noting: &problems).map(\.range) ?? []
      #expect(reads[file] == expected.map { places[$0] })
    }
  }

  /// `anUnreadablePictureIsReported()` fails if nobody learns why a picture cannot be read, or if
  /// the app goes on asking a disk that does not deliver.
  @Test func anUnreadablePictureIsReported() async throws {
    let isGone = Mutex(false)
    var video = TestVideo()
    video.add(
      (0..<4).map { [UInt8($0)] }, lasting: 15_000, as: .pictures(width: 1920, height: 1080))
    let content = video.bytes
    let file = MemoryFile(size: content.count) { (part) throws(FileError) in
      if content[part] == [2], isGone.withLock({ $0 }) { throw .unreadable(.ioError) }
      return Array(content[part])
    }
    let joined = JoinedVideo([try await RecordedVideo(file)])
    let start = VideoTime(nanoseconds: 0)
    let whole = start..<start.advanced(by: joined.length)
    try await joined.checkPictures(during: whole)
    isGone.withLock { $0 = true }
    let before = file.reads.count
    await #expect(throws: FileError.unreadable(.ioError)) {
      try await joined.checkPictures(during: whole)
    }
    #expect(file.reads.count == before + 3)
  }

  /// `nothingIsInventedForOtherFiles()` fails if a value is shown during a file that has none, or
  /// if it does not come back afterwards.
  @Test func nothingIsInventedForOtherFiles() async throws {
    var recording = TestRecording()
    recording.sensors = [clock, halves]
    var silent = recording
    silent.sensors = [halves]
    let files = [recording.file(0..<3), silent.file(3..<6), recording.file(6..<9)]
    let found = try await join(files).measurements(of: [.sensitivity])
    #expect(found.values.keys.map(\.self) == [.sensitivity])
    guard case .numbers(let times)? = found.values[.sensitivity] else { return }
    let known = (0..<9).map { second in
      times.value(at: SourceTime(nanoseconds: Int64(second) * 1_000_000_000 + 500_000_000)) != nil
    }
    #expect(known == [true, true, true, false, false, false, true, true, true])
  }

  /// `theFirstSensorCounts()` fails if the values jump between two sensors that measure the same.
  @Test func theFirstSensorCounts() async throws {
    var recording = TestRecording()
    let zero = sensor(rate: 10) { .gpmf("ISOE", "d", $0.map { _ in Double(0).bitPattern }) }
    recording.sensors = [clock, zero]
    let found = try await measure([recording.file(0..<3), recording.file(3..<6)])
    guard case .numbers(let times)? = found[.sensitivity] else {
      Issue.record("The readings were not found.")
      return
    }
    #expect(times.values.count > 100 && times.values.filter { $0 == 0 }.count == 1)
  }

  /// `damageIsReported()` fails if a part of the telemetry is missing and nobody learns about it,
  /// or if everything around it is lost too.
  @Test func damageIsReported() async throws {
    var recording = TestRecording()
    let damaged = sensor(rate: 10) { times in
      times.contains(4.5)
        ? .gpmf("ISOE", "B", axes: 2, times.flatMap { _ in [UInt8(1), 2] })
        : .gpmf("ISOE", "d", times.map(\.bitPattern))
    }
    recording.sensors = [damaged]
    let video = try await join([recording.file(0..<3), recording.file(3..<6)])
    let found = try await video.measurements(of: [.sensitivity])
    #expect(found.problems.count == 1)
    guard case .numbers(let times)? = found.values[.sensitivity] else { return }
    #expect(
      times.values.map { Int($0) } == [0, 1, 2, 3, 5].flatMap { Array(repeating: $0, count: 10) })
  }

  /// `readingStopsWhenItIsNotNeeded()` fails if the app goes on reading hours of telemetry after
  /// the project was closed.
  @Test func readingStopsWhenItIsNotNeeded() async throws {
    var recording = TestRecording()
    recording.sensors = [clock]
    let video = try await join([recording.file(0..<3)])
    let task = Task {
      unsafe withUnsafeCurrentTask { unsafe $0?.cancel() }
      return try await video.measurements(of: [.sensitivity]).values.count
    }
    await #expect(throws: FileError.cancelled) { try await task.value }
  }
}
