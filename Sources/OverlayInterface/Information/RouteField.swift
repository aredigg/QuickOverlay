// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import TelemetryAnalysis

/// `RouteField` tells what the satellites say about the recording that is seen.
///
/// ## Purpose
///
/// Shows whether the positions are good enough to be used, and what kind of a ride it was.
struct RouteField: View {
  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The field follows it.
  private let workspace: ProjectWorkspace

  /// `isOpen` tells whether the field is open.
  ///
  /// `Bool`. The app remembers it for all windows.
  @AppStorage("isRouteFieldOpen") private var isOpen = true

  /// `init(_:)` creates the field.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Holds the project.
  init(_ workspace: ProjectWorkspace) {
    self.workspace = workspace
  }

  /// `body` is a list of facts.
  ///
  /// `some View`. A wheel turns until they are known.
  var body: some View {
    DisclosureGroup(.satellites, isExpanded: $isOpen) {
      let telemetry = workspace.shownTelemetry
      if let route = telemetry?.route {
        FactList(RouteFacts(of: route).list)
        if let line = route.line, !line.pieces.isEmpty { RouteMap(of: line) }
      } else if telemetry?.sensors != nil {
        Text(.noPositions).foregroundStyle(.secondary)
      } else if telemetry?.isFinished != true {
        ProgressView().controlSize(.small)
      }
    }
  }
}
