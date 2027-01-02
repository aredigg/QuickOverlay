// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import OverlayFoundation
import OverlayModel
import Telemetry
import TelemetryAnalysis

/// `TelemetryReading` puts on a video what the camera has measured, as soon as it is known.
///
/// ## Purpose
///
/// From a slow disk, the telemetry of a long recording takes many seconds. The video can be
/// watched meanwhile. The gauges are there from the start, and show 0 as long as nothing is known.
@Observable @MainActor final class TelemetryReading {
  /// `Findings` is the result of reading.
  ///
  /// ## Purpose
  ///
  /// Holds together everything that appears at the same moment.
  private struct Findings {
    /// `measured` is everything that items can show.
    ///
    /// `[MeasurementKind: MeasurementValues]`. Empty if the camera has measured nothing.
    let measured: [MeasurementKind: MeasurementValues]

    /// `sensors` is what the camera has measured.
    ///
    /// `[FoundSensor]`. Empty if it has measured nothing.
    let sensors: [FoundSensor]

    /// `route` is what the satellites tell.
    ///
    /// `RouteSummary?`. `nil` if the camera has no receiver.
    let route: RouteSummary?
  }

  /// `kinds` is what is read.
  ///
  /// `Set<MeasurementKind>`. Everything at the same time, because the disk needs far longer than
  /// the Mac. Reading more kinds therefore hardly takes more time.
  private static let kinds = RouteSummary.kinds.union(ItemMeasure.allCases.flatMap(\.sources))

  /// `recording` is what is read.
  ///
  /// `JoinedVideo`. Keeps its telemetry once it was read.
  let recording: JoinedVideo

  /// `progress` tells how much is read.
  ///
  /// `ProgressManager`. From 0 to 1.
  let progress = ProgressManager(totalCount: 1)

  /// `isFinished` tells if there is nothing more to wait for.
  ///
  /// `Bool`. Also `true` if it did not work.
  private(set) var isFinished = false

  /// `measured` is everything that items can show.
  ///
  /// `[MeasurementKind: MeasurementValues]`. Empty until it is read, and if this did not work.
  private(set) var measured: [MeasurementKind: MeasurementValues] = [:]

  /// `sensors` is what the camera has measured, and how often.
  ///
  /// `[FoundSensor]?`. `nil` until it is read, and if this did not work.
  private(set) var sensors: [FoundSensor]?

  /// `route` is what the satellites tell about the whole recording.
  ///
  /// `RouteSummary?`. `nil` until it is read, and if the camera has no receiver.
  private(set) var route: RouteSummary?

  /// `problem` tells why the gauges stay at 0.
  ///
  /// `FileError?`. `nil` if all is well, also if the camera has measured nothing.
  private(set) var problem: FileError?

  /// `work` reads.
  ///
  /// `Task<Void, Never>?`. Ends when nobody needs this any more.
  @ObservationIgnored private var work: Task<Void, Never>?

  /// `init(of:courtesy:)` starts to read.
  ///
  /// - Parameters:
  ///   - recording: `JoinedVideo`. The recording.
  ///   - courtesy: `DiskCourtesy`. Lets the player of the window use the disk first.
  init(of recording: JoinedVideo, courtesy: DiskCourtesy) {
    self.recording = recording
    work = Task { [weak self, progress] in
      let result = await Result { () async throws(FileError) in
        let values = try await recording.measurements(
          of: Self.kinds,
          progress: progress.subprogress(assigningCount: 1),
          courtesy: courtesy
        ).values
        let sensors = try await recording.sensors(courtesy: courtesy)
        let route = await Self.route(in: values, of: recording)
        return Findings(measured: values, sensors: sensors, route: route)
      }
      self?.finish(result)
    }
  }

  /// `deinit` stops reading, because nobody needs it any more.
  deinit {
    work?.cancel()
  }

  /// `route(in:of:)` summarizes the recording, on another thread than that of the interface.
  ///
  /// A recording of some hours has hundreds of thousands of readings.
  ///
  /// - Parameters:
  ///   - values: `[MeasurementKind: MeasurementValues]`. What was measured.
  ///   - recording: `JoinedVideo`. The recording.
  /// - Returns: `RouteSummary?`. `nil` if there is no receiver.
  @concurrent private static func route(
    in values: [MeasurementKind: MeasurementValues], of recording: JoinedVideo
  ) async -> RouteSummary? {
    RouteSummary(of: values, lasting: recording.length)
  }

  /// `finish(_:)` notes what was measured, or why this is not known.
  ///
  /// - Parameter result: `Result<Findings, FileError>`. What was found, or what went wrong.
  private func finish(_ result: Result<Findings, FileError>) {
    switch result {
    case .success(let found):
      (measured, sensors, route) = (found.measured, found.sensors, found.route)
    case .failure(let error): problem = error
    }
    isFinished = true
  }
}
