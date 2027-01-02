// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import SwiftUI

/// `TelemetrySign` tells that something is still missing on the video.
///
/// ## Purpose
///
/// Without it, somebody could think that the camera has measured nothing. If all is well, nothing
/// is seen.
struct TelemetrySign: View {
  /// `reading` reads the telemetry.
  ///
  /// `TelemetryReading?`. The view follows it. `nil` if there is no video.
  private let reading: TelemetryReading?

  /// `isExplained` tells if the user wants to know what is wrong.
  ///
  /// `Bool`. The explanation is next to the sign.
  @State private var isExplained = false

  /// `init(_:)` creates the view.
  ///
  /// - Parameter reading: `TelemetryReading?`. Reads the telemetry.
  init(_ reading: TelemetryReading?) {
    self.reading = reading
  }

  /// `body` is a small circle that fills, or a sign that explains what is wrong.
  ///
  /// `some View`. The circle appears only if the work takes more than half a second.
  var body: some View {
    ZStack {
      if let reading, let explanation = reading.problem?.explanation {
        Button(.telemetryMissing, systemImage: "exclamationmark.triangle") { isExplained = true }
          .labelStyle(.iconOnly)
          .buttonStyle(.borderless)
          .help(.telemetryMissing)
          .popover(isPresented: $isExplained) { text(of: explanation) }
      } else if let reading, !reading.isFinished {
        ProgressView(value: reading.progress.fractionCompleted)
          .progressViewStyle(.circular)
          .controlSize(.small)
          .help(.readingTelemetry)
          .accessibilityLabel(Text(.readingTelemetry))
          .appearsLate()
      }
    }
    .animation(.default, value: reading?.isFinished)
  }

  /// `text(of:)` is the explanation.
  ///
  /// - Parameter explanation: `ErrorExplanation`. What is wrong with the file.
  /// - Returns: `some View`. What is missing, why, and what the user can do.
  private func text(of explanation: ErrorExplanation) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(.telemetryMissing).font(.headline)
      Text(explanation.reason)
      Text(explanation.advice)
    }
    .frame(width: 280, alignment: .leading)
    .padding()
  }
}
