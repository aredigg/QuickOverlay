// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Telemetry
import TestSupport
import Testing

@testable import OverlayInterface

/// `VideoFactsTests` guards what the user reads about a recording.
@Suite struct VideoFactsTests {
  /// `american` writes numbers and dates the same way on every Mac.
  ///
  /// `Locale`. With a comma between thousands.
  private let american = Locale(identifier: "en_US")

  /// `join(_:of:)` reads the files of a recording.
  ///
  /// - Parameters:
  ///   - files: `[Range<Int>]`. The seconds that are in each file.
  ///   - recording: `TestRecording`. What the camera has recorded.
  /// - Returns: `JoinedVideo`. All files as one.
  /// - Throws: `any Error`. If an invented video is damaged.
  private func join(
    _ files: [Range<Int>], of recording: TestRecording
  ) async throws -> JoinedVideo {
    var videos: [RecordedVideo] = []
    for seconds in files {
      videos.append(try await RecordedVideo(MemoryFile(recording.file(seconds))))
    }
    return JoinedVideo(videos)
  }

  /// `lines(_:)` writes facts so that they can be compared.
  ///
  /// - Parameter facts: `[Fact]`. Some facts.
  /// - Returns: `[String]`. One line for each, with ordinary spaces only.
  private func lines(_ facts: [Fact]) -> [String] {
    facts.map { fact in
      ["\(fact.name): \(fact.value)", fact.note].compactMap(\.self).joined(separator: " | ")
        .replacing(/\s/, with: " ")
    }
  }

  /// `everyFactIsRight()` fails if something about the files is missing, wrong or in another unit
  /// than the user expects.
  @Test func everyFactIsRight() async throws {
    var recording = TestRecording()
    let settings: [(FourCharacterCode, String)] = [
      ("FMWR", "HD9.01.01.72.00"), ("VFOV", "L"), ("ZFOV", "92.4"), ("EISE", "Y"), ("PRTN", "N"),
      ("PTEV", "-0.5"), ("PIMX", "6400"), ("TZON", "120"),
    ]
    recording.settings = settings.flatMap { [UInt8].gpmf($0.0, $0.1) }
    recording.marks = [1000, 2500]
    let facts = VideoFacts(of: try await join([0..<30, 30..<61], of: recording), locale: american)
    #expect(
      lines(facts.general) == [
        "Camera: HERO9 Black",
        "Date: May 12, 2024 at 10:30 AM | Time zone unknown",
        "Length: 1:01", "Files: 2", "Picture size: 3840 × 2160", "Frame rate: 10 fps",
        "Format: HEVC", "Highlights: 4",
      ])
    #expect(
      lines(facts.settings) == [
        "Firmware: HD9.01.01.72.00", "Field of view: Linear", "Angle of view: 92°",
        "Stabilization: On", "Manual control: Off", "Exposure correction: -0.5 EV",
        "Highest ISO: 6400", "Time zone: GMT+2",
      ])
  }

  /// `nothingIsInvented()` fails if an old camera gets facts that its files do not tell.
  @Test func nothingIsInvented() async throws {
    var recording = TestRecording()
    (recording.sensors, recording.date) = (nil, nil)
    let facts = VideoFacts(of: try await join([0..<2], of: recording), locale: american)
    #expect(facts.general.map(\.name) == ["Length", "Picture size", "Frame rate", "Format"])
    #expect(facts.settings == [])
  }

  /// `everySensorIsListedOnce()` fails if a sensor is missing, if it appears again for each file,
  /// if its rate is wrong, or if the most useful one is not at the top.
  @Test func everySensorIsListedOnce() async throws {
    var recording = TestRecording()
    let unknown = TestStream(rate: 0.5) { times in
      .gpmf("STNM", "Magic") + .gpmf("MAGI", "B", times.map { _ in UInt8(1) })
    }
    let silent = TestStream(rate: 1) { _ in .gpmf("STNM", "Silence") }
    recording.sensors = [unknown, .speed, silent]
    let video = try await join([0..<20, 20..<40], of: recording)
    let sensors = try await video.sensors()
    #expect(
      lines(VideoFacts(of: video, locale: american).facts(about: sensors)) == [
        "GPS: 18 per second | Place · Height above the ellipsoid · Speed · Speed in 3D · "
          + "Time from satellites · Satellite fix · Dilution (DOP)",
        "Exposure time: 10 per second",
        "Magic: 0.5 per second",
      ])
  }

  /// `aShareIsNeverPraised()` fails if a receiver that lost its position for a moment gets 100 %.
  @Test func aShareIsNeverPraised() {
    #expect(FactWriter(locale: american).share(0.9999) == "99%")
    #expect(FactWriter(locale: american).share(1) == "100%")
  }

  /// `everyNameIsDifferent()` fails if the user cannot tell two measurements or settings apart.
  @Test func everyNameIsDifferent() {
    let measured = MeasurementKind.allCases.map { String(localized: $0.name) }
    let settings = SettingKind.allCases.map { String(localized: $0.name) }
    #expect(Set(measured).count == measured.count && Set(settings).count == settings.count)
  }
}
