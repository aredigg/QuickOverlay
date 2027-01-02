// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import OverlayModel
import Testing

@testable import OverlayInterface

/// `ItemSettingsPanelTests` guards which settings are offered, and what they change.
@Suite @MainActor struct ItemSettingsPanelTests {
  /// `workspace(with:)` makes a project with some items, and selects them.
  ///
  /// - Parameter templates: `[ItemTemplate]`. The items.
  /// - Returns: `ProjectWorkspace`. Without any video.
  private func workspace(with templates: [ItemTemplate]) -> ProjectWorkspace {
    let workspace = ProjectWorkspace(OverlayProject())
    workspace.project.change("Add") {
      $0.items = templates.enumerated().map {
        OverlayItem($1, at: [500 * Double($0) + 300, 500], in: [1920, 1080])
      }
    }
    workspace.editor.selection = Set(workspace.project.items.map(\.id))
    return workspace
  }

  /// `onlyUsefulSettingsAreShown(_:units:hasScale:)` fails if the panel offers something that
  /// changes nothing, or that means something else for each of the selected items.
  ///
  /// - Parameters:
  ///   - templates: `[ItemTemplate]`. The selected items.
  ///   - units: `Int`. How many units there must be to choose from.
  ///   - hasScale: `Bool`. Whether the scale can be changed.
  @Test(
    arguments: [
      ([ItemTemplate(.speed, as: .dial)], 4, true), ([ItemTemplate(.speed, as: .digits)], 4, false),
      ([ItemTemplate(.sensitivity, as: .bar)], 0, true),
      ([ItemTemplate(.speed, as: .dial), ItemTemplate(.speedInSpace, as: .bar)], 4, true),
      ([ItemTemplate(.speed, as: .dial), ItemTemplate(.height, as: .bar)], 0, false),
      ([], 0, false),
    ] as [([ItemTemplate], Int, Bool)])
  func onlyUsefulSettingsAreShown(_ templates: [ItemTemplate], units: Int, hasScale: Bool) {
    let items = workspace(with: templates).selectedItems
    #expect(items.units.count == units && items.hasScale == hasScale)
  }

  /// `severalItemsAreChangedTogether()` fails if a setting reaches only one of the selected items,
  /// if the user has to undo it for each of them, or if the panel claims that items agree which do
  /// not.
  @Test func severalItemsAreChangedTogether() {
    let workspace = workspace(
      with: [ItemTemplate(.speed, as: .dial), ItemTemplate(.speedInSpace, as: .digits)])
    let (project, before) = (workspace.project, workspace.project.items)
    #expect(workspace.selectedItems.shared(\.style) == nil)
    #expect(workspace.selectedItems.shared(\.settings.unit) == .some(nil))
    workspace.selectedItems.set(\.unit, to: .knots, .changeUnit)
    #expect(project.items.map(\.settings.unit) == [.knots, .knots])
    #expect(workspace.selectedItems.unit == .knots)
    workspace.selectedItems.set(\.font, to: "Futura", .changeFont)
    #expect(project.items.map(\.settings.font) == ["Futura", "Futura"])
    #expect(project.undoManager.undoActionName == "Change Font")
    project.undoManager.undo()
    workspace.selectedItems.show(as: .bar)
    #expect(workspace.selectedItems.shared(\.style) == .bar)
    #expect(project.undoManager.undoActionName == "Change Style")
    project.undoManager.undo()
    project.undoManager.undo()
    #expect(project.items == before)
  }

  /// `aSliderIsOneChange()` fails if each step of the slider has to be undone, if an item that was
  /// large for a moment does not come back to its place, or if a locked item changes its size.
  @Test func aSliderIsOneChange() {
    let workspace = workspace(with: [ItemTemplate(.speed, as: .dial)])
    let (project, before) = (workspace.project, workspace.project.items)
    for zoom in [1.5, 4, 2, 1] { workspace.selectedItems.resize(to: zoom) }
    #expect(project.items == before && project.snapshot.items == before)
    workspace.selectedItems.resize(to: 2)
    workspace.selectedItems.endResizing()
    #expect(project.snapshot.items.map(\.size) == [[648, 648]])
    #expect(project.undoManager.undoActionName == "Change Size")
    workspace.selectedItems.perform(.lock)
    workspace.selectedItems.resize(to: 1)
    workspace.selectedItems.endResizing()
    #expect(project.snapshot.items.map(\.size) == [[648, 648]])
  }
}
