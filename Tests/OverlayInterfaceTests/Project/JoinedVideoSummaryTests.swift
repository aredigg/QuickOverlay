// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Telemetry
import TestSupport
import Testing

@testable import OverlayInterface

/// `JoinedVideoSummaryTests` guards that the user can tell recordings apart without playing them.
@Suite struct JoinedVideoSummaryTests {
  /// `everyDetailIsRight(_:hasTelemetry:_:_:)` fails if a detail is missing or wrong, for example
  /// if the length is only that of the first file.
  ///
  /// - Parameters:
  ///   - files: `[Range<Int>]`. The seconds of the recording that are in each file.
  ///   - hasTelemetry: `Bool`. `false` for an old camera, which does not write its name.
  ///   - pattern: `Duration.TimeFormatStyle.Pattern`. How the length is written.
  ///   - details: `String`. What the user should read after the length.
  /// - Throws: `any Error`. If an invented video is damaged.
  @Test(
    arguments: [
      ([0..<3], true, .minuteSecond, "3840 × 2160 · HERO9 Black"),
      ([0..<30, 30..<61], true, .minuteSecond, "2 files · 3840 × 2160 · HERO9 Black"),
      ([0..<2000, 2000..<3725], false, .hourMinuteSecond, "2 files · 3840 × 2160"),
    ] as [([Range<Int>], Bool, Duration.TimeFormatStyle.Pattern, String)])
  func everyDetailIsRight(
    _ files: [Range<Int>], hasTelemetry: Bool, _ pattern: Duration.TimeFormatStyle.Pattern,
    _ details: String
  ) async throws {
    var recording = TestRecording()
    if !hasTelemetry { recording.sensors = nil }
    var videos: [RecordedVideo] = []
    for seconds in files {
      videos.append(try await RecordedVideo(MemoryFile(recording.file(seconds))))
    }
    let length = Duration.seconds(files.last?.upperBound ?? 0).formatted(.time(pattern: pattern))
    #expect(JoinedVideo(videos).summary == "\(length) · \(details)")
  }
}
