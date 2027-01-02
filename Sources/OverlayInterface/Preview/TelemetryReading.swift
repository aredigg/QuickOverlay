// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MediaPipeline
import Observation
import OverlayFoundation
import OverlayModel
import OverlayRendering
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

    /// `overlay` is what is shown on the video.
    ///
    /// `GaugeOverlay?`. `nil` only if the recording has no pictures.
    let overlay: GaugeOverlay?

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

  /// `overlay` is what is shown on the video.
  ///
  /// `GaugeOverlay?`. `nil` only if the recording has no pictures.
  @ObservationIgnored private var overlay: GaugeOverlay?

  /// `screen` shows the video.
  ///
  /// `PreviewScreen?`. `nil` until it exists, and when the recording is closed.
  @ObservationIgnored private weak var screen: PreviewScreen?

  /// `work` reads.
  ///
  /// `Task<Void, Never>?`. Ends when nobody needs this any more.
  @ObservationIgnored private var work: Task<Void, Never>?

  /// `init(of:on:courtesy:)` starts to read.
  ///
  /// - Parameters:
  ///   - recording: `JoinedVideo`. The recording.
  ///   - size: `PictureSize?`. How large its pictures are. `nil` if it has none.
  ///   - courtesy: `DiskCourtesy`. Lets the player of the window use the disk first.
  init(of recording: JoinedVideo, on size: PictureSize?, courtesy: DiskCourtesy) {
    self.recording = recording
    overlay = Self.overlay(with: [:], on: size)
    work = Task { [weak self, progress] in
      let result = await Result { () async throws(FileError) in
        let values = try await recording.measurements(
          of: Self.kinds,
          progress: progress.subprogress(assigningCount: 1),
          courtesy: courtesy
        ).values
        let sensors = try await recording.sensors(courtesy: courtesy)
        let (overlay, route) = await Self.prepared(with: values, of: recording, on: size)
        return Findings(measured: values, overlay: overlay, sensors: sensors, route: route)
      }
      self?.finish(result)
    }
  }

  /// `deinit` stops reading, because nobody needs it any more.
  deinit {
    work?.cancel()
  }

  /// `show(on:)` lets the values appear on a screen, now or later.
  ///
  /// - Parameter screen: `PreviewScreen`. Shows the recording.
  func show(on screen: PreviewScreen) {
    self.screen = screen
    screen.show(overlay)
  }

  /// `prepared(with:of:on:)` prepares what is shown, on another thread than that of the interface.
  ///
  /// A recording of some hours has hundreds of thousands of readings.
  ///
  /// - Parameters:
  ///   - values: `[MeasurementKind: MeasurementValues]`. What was measured.
  ///   - recording: `JoinedVideo`. The recording.
  ///   - size: `PictureSize?`. How large the pictures are.
  /// - Returns: `(GaugeOverlay?, RouteSummary?)`. Nothing to show if there are no pictures, and no
  ///   summary if there is no receiver.
  @concurrent private static func prepared(
    with values: [MeasurementKind: MeasurementValues], of recording: JoinedVideo,
    on size: PictureSize?
  ) async -> (GaugeOverlay?, RouteSummary?) {
    (overlay(with: values, on: size), RouteSummary(of: values, lasting: recording.length))
  }

  /// `overlay(with:on:)` puts the gauges where they belong.
  ///
  /// - Parameters:
  ///   - values: `[MeasurementKind: MeasurementValues]`. What was measured.
  ///   - size: `PictureSize?`. How large the pictures are.
  /// - Returns: `GaugeOverlay?`. `nil` if there are no pictures.
  private nonisolated static func overlay(
    with values: [MeasurementKind: MeasurementValues], on size: PictureSize?
  ) -> GaugeOverlay? {
    size.flatMap { GaugeOverlay(speedIn: values, space: $0.space, locale: .current) }
  }

  /// `finish(_:)` shows what was measured, or remembers why this is not possible.
  ///
  /// - Parameter result: `Result<Findings, FileError>`. What was found, or what went wrong.
  private func finish(_ result: Result<Findings, FileError>) {
    switch result {
    case .success(let found):
      (overlay, measured) = (found.overlay, found.measured)
      (sensors, route) = (found.sensors, found.route)
      screen?.show(overlay)
    case .failure(let error): problem = error
    }
    isFinished = true
  }
}
