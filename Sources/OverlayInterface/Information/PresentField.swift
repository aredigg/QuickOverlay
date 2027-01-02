// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import SwiftUI
import Telemetry

/// `PresentField` tells what was measured when the picture was recorded that is seen.
///
/// ## Purpose
///
/// The user can look for a moment, and check what the items on the video will show.
struct PresentField: View {
  /// `Wish` is what shall be read.
  ///
  /// ## Purpose
  ///
  /// The field only works when one of these changes.
  private struct Wish: Equatable {
    /// `clip` is the recording.
    ///
    /// `ObjectIdentifier?`. `nil` if none is seen.
    let clip: ObjectIdentifier?

    /// `moment` is the time of the picture.
    ///
    /// `VideoTime`. While a video is played, only four times in a second. Nobody could read more.
    let moment: VideoTime

    /// `isPossible` tells if the telemetry was read.
    ///
    /// `Bool`. Nothing can be shown before.
    let isPossible: Bool
  }

  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The field follows it.
  private let workspace: ProjectWorkspace

  /// `isOpen` tells whether the field is open.
  ///
  /// `Bool`. The app remembers it for all windows. A closed field does no work.
  @AppStorage("isPresentFieldOpen") private var isOpen = true

  /// `facts` are the lines.
  ///
  /// `[Fact]`. The old ones stay until the new ones are there.
  @State private var facts: [Fact] = []

  /// `init(_:)` creates the field.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Holds the project.
  init(_ workspace: ProjectWorkspace) {
    self.workspace = workspace
  }

  /// `body` is one line for each measurement.
  ///
  /// `some View`. Empty until the telemetry was read.
  var body: some View {
    DisclosureGroup(.present, isExpanded: $isOpen) {
      VStack(alignment: .leading, spacing: 10) {
        FactList(facts)
        if facts.isEmpty, workspace.shownTelemetry?.sensors != nil {
          Text(.noSensors).foregroundStyle(.secondary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .task(id: wish) { await read() }
    }
  }

  /// `wish` is what shall be read now.
  ///
  /// `Wish`. Changes with the picture.
  private var wish: Wish {
    Wish(
      clip: workspace.preview.visible?.id,
      moment: workspace.playback.readableTime,
      isPossible: workspace.shownTelemetry?.sensors != nil)
  }

  /// `read()` finds what was measured at this moment.
  private func read() async {
    let wish = wish
    guard let telemetry = workspace.shownTelemetry, let sensors = telemetry.sensors else {
      facts = []
      return
    }
    let kinds = sensors.flatMap(\.kinds)
    let measured = try? await telemetry.recording.measurements(
      of: Set(kinds), around: wish.moment)
    guard let measured, !Task.isCancelled else { return }
    facts = PresentFacts(measured, at: wish.moment).facts(about: kinds)
  }
}
