// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import Telemetry

/// `VideoField` tells what the files say about the recording that is seen.
///
/// ## Purpose
///
/// Shows at a glance which camera it was, how it was set, and what it has measured. So the user
/// knows what can be put on the video.
struct VideoField: View {
  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The field follows it.
  private let workspace: ProjectWorkspace

  /// `isOpen` tells whether the field is open.
  ///
  /// `Bool`. The app remembers it for all windows.
  @AppStorage("isVideoFieldOpen") private var isOpen = true

  /// `areSettingsOpen` tells whether the settings of the camera are seen.
  ///
  /// `Bool`. Closed at first, because there are many of them.
  @AppStorage("areCameraSettingsOpen") private var areSettingsOpen = false

  /// `areSensorsOpen` tells whether the sensors are seen.
  ///
  /// `Bool`. The app remembers it for all windows.
  @AppStorage("areSensorsOpen") private var areSensorsOpen = true

  /// `init(_:)` creates the field.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Holds the project.
  init(_ workspace: ProjectWorkspace) {
    self.workspace = workspace
  }

  /// `body` is a list of facts, with two parts that can be closed.
  ///
  /// `some View`. Only the title if a file is missing.
  var body: some View {
    DisclosureGroup(.video, isExpanded: $isOpen) {
      if let video = workspace.shownVideo {
        let facts = VideoFacts(of: video)
        FactList(facts.general)
        if !facts.settings.isEmpty {
          DisclosureGroup(.cameraSettings, isExpanded: $areSettingsOpen) {
            FactList(facts.settings)
          }
        }
        DisclosureGroup(.sensors, isExpanded: $areSensorsOpen) {
          if let sensors = workspace.shownTelemetry?.sensors {
            FactList(facts.facts(about: sensors))
            if sensors.isEmpty { Text(.noSensors).foregroundStyle(.secondary) }
          } else if workspace.shownTelemetry?.isFinished != true {
            ProgressView().controlSize(.small)
          }
        }
      }
    }
  }
}
