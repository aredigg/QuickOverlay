// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import SwiftUI

/// `GridField` changes how fine the grid is.
///
/// ## Purpose
///
/// Is only there while items are placed on the grid.
struct GridField: View {
  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The grid belongs to the project, and is the same for all items.
  private let workspace: ProjectWorkspace

  /// `init(_:)` creates the field.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Holds the project.
  init(_ workspace: ProjectWorkspace) {
    self.workspace = workspace
  }

  /// `body` is the number of columns and rows, with two buttons.
  ///
  /// `some View`. Items on the grid find new cells at once.
  var body: some View {
    let project = workspace.project
    let counts = project.layout(in: workspace.space).grid.counts
    Stepper(
      value: Binding(
        get: { project.snapshot.gridCells ?? PlacementGrid.standard },
        set: { count in
          project.change(.changeGrid) {
            $0.gridCells = count == PlacementGrid.standard ? nil : count
          }
        }), in: PlacementGrid.range
    ) {
      LabeledContent(.grid) {
        Text(.cellCounts(columns: Int(counts.x), rows: Int(counts.y))).monospacedDigit()
      }
    }
  }
}
