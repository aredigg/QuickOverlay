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

/// `TelemetryReading` puts on a video what the camera has measured, as soon as it is known.
///
/// ## Purpose
///
/// From a slow disk, the telemetry of a long recording takes many seconds. The video can be
/// watched meanwhile.
@Observable @MainActor final class TelemetryReading {
  /// `progress` tells how much is read.
  ///
  /// `ProgressManager`. From 0 to 1.
  let progress = ProgressManager(totalCount: 1)

  /// `isFinished` tells if there is nothing more to wait for.
  ///
  /// `Bool`. Also `true` if it did not work.
  private(set) var isFinished = false

  /// `problem` tells why nothing is shown on the video.
  ///
  /// `FileError?`. `nil` if all is well, also if the camera has measured nothing.
  private(set) var problem: FileError?

  /// `overlay` is what is shown on the video.
  ///
  /// `GaugeOverlay?`. `nil` if it is not known yet, or if there is nothing to show.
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
    work = Task { [weak self, progress] in
      let measured = await Result { () async throws(FileError) in
        try await recording.measurements(
          of: [.groundSpeed, .spaceSpeed], progress: progress.subprogress(assigningCount: 1),
          courtesy: courtesy
        ).values
      }
      self?.finish(measured, on: size)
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

  /// `finish(_:on:)` prepares what is shown.
  ///
  /// - Parameters:
  ///   - measured: `Result<[MeasurementKind: MeasurementValues], FileError>`. What was measured, or
  ///     why it cannot be read.
  ///   - size: `PictureSize?`. How large the pictures are.
  private func finish(
    _ measured: Result<[MeasurementKind: MeasurementValues], FileError>, on size: PictureSize?
  ) {
    switch measured {
    case .success(let values):
      overlay = size.flatMap { GaugeOverlay(speedIn: values, space: $0.space, locale: .current) }
      screen?.show(overlay)
    case .failure(let error): problem = error
    }
    isFinished = true
  }
}
