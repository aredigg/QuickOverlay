// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Telemetry
import TelemetryAnalysis
import TestSupport
import Testing

@testable import OverlayInterface

/// `RouteFactsTests` guards what the user reads about the positions of a recording.
@Suite struct RouteFactsTests {
  /// `everyFactIsRight(country:note:facts:)` fails if something is missing, wrong, or in another
  /// unit than the user expects.
  ///
  /// - Parameters:
  ///   - country: `String`. The language and the region of the user.
  ///   - note: `String`. What stands below the quality.
  ///   - facts: `[String]`. What they should read.
  /// - Throws: `any Error`. If the recording cannot be read.
  @Test(
    arguments: [
      (
        "en_US", "DOP 1.5 · position known 100% of the time",
        [
          "Start: May 12, 2024 at 12:30 PM", "End: May 12, 2024 at 12:31 PM", "Distance: 0.00 mi",
          "Highest speed: 22.4 mph", "Average speed: 0.0 mph",
        ]
      ),
      (
        "nb_NO", "DOP 1,5 · position known 100 % of the time",
        [
          "Start: 12. mai 2024, 12:30", "End: 12. mai 2024, 12:31", "Distance: 0,00 km",
          "Highest speed: 36,0 km/t", "Average speed: 0,0 km/t",
        ]
      ),
    ]) func everyFactIsRight(country: String, note: String, facts: [String]) async throws
  {
    var recording = TestRecording()
    recording.sensors = [.speed]
    let video = JoinedVideo([try await RecordedVideo(MemoryFile(recording.file(0..<70)))])
    let measured = try await video.measurements(of: RouteSummary.kinds).values
    let route = try #require(RouteSummary(of: measured, lasting: video.length))
    let zone = try #require(TimeZone(identifier: "Europe/Oslo"))
    let list = RouteFacts(of: route, locale: Locale(identifier: country), zone: zone).list
    let lines = list.map { "\($0.name): \($0.value)".replacing(/\s/, with: " ") }
    #expect(lines == ["Quality: Excellent"] + facts)
    #expect(list.first?.note?.replacing(/\s/, with: " ") == note)
  }
}
