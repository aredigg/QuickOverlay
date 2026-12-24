// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Telemetry
import TestSupport
import Testing

extension SpeedTests {
  /// `Recording` guards that a video is ready soon after it was opened.
  @Suite struct Recording {
    /// `videosOpenQuickly()` fails if a person must wait for a video of ten minutes, or if some of
    /// its telemetry is missing.
    @Test func videosOpenQuickly() async throws {
      try await TemporaryFolder.use { folder in
        let place = folder.appending(path: "ten.mp4")
        try Data(TenMinuteVideo.bytes).write(to: place)
        let goal = SpeedGoal(name: "Opening a video of ten minutes", limit: .milliseconds(100))
        let readings = await goal.check(pieces: 1) { await readings(at: place) }
        #expect(readings == TenMinuteVideo.readings)
      }
    }

    /// `readings(at:)` opens a video, and reads all measurements.
    ///
    /// - Parameter place: `URL`. Where the file is.
    /// - Returns: `Int?`. How many readings there are. `nil` if something is damaged.
    private func readings(at place: URL) async -> Int? {
      guard let file = try? await DiskFile(place),
        let recording = try? await GoProRecording(from: file)
      else { return nil }
      var problems = recording.problems
      let count = recording.streams.reduce(0) { sum, stream in
        let measured = stream.measurements(noting: &problems)
        return sum + (measured.values.map(count).max() ?? 0)
      }
      return problems.isEmpty ? count : nil
    }

    /// `count(_:)` tells how many readings a measurement has.
    ///
    /// - Parameter values: `MeasurementValues`. The measurement.
    /// - Returns: `Int`. Zero for kinds that the invented video does not have.
    private func count(_ values: MeasurementValues) -> Int {
      switch values {
      case .numbers(let series): series.values.count
      case .places(let series): series.values.count
      case .vectors(let series): series.values.count
      case .orientations(let series): series.values.count
      default: 0
      }
    }
  }
}
