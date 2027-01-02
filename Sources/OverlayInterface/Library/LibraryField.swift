// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import SwiftUI

/// `LibraryField` lists the items of one class.
///
/// ## Purpose
///
/// Can be closed, so that the user finds the classes that matter. The app remembers it.
struct LibraryField: View {
  /// `itemClass` is the class.
  ///
  /// `ItemClass`. Its name is the title.
  private let itemClass: ItemClass

  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The pictures of the items follow its video.
  private let workspace: ProjectWorkspace

  /// `isOpen` tells if the items are seen.
  ///
  /// `Bool`. Stored for the app. At first, only the speed is open, so all classes can be seen.
  @AppStorage private var isOpen: Bool

  /// `init(of:in:)` creates the field.
  ///
  /// - Parameters:
  ///   - itemClass: `ItemClass`. The class.
  ///   - workspace: `ProjectWorkspace`. Holds the project.
  init(of itemClass: ItemClass, in workspace: ProjectWorkspace) {
    self.itemClass = itemClass
    self.workspace = workspace
    _isOpen = AppStorage(wrappedValue: itemClass == .speed, "isLibraryOpen.\(itemClass.rawValue)")
  }

  /// `body` is the title with the items below it.
  ///
  /// `some View`. A short note stands there if the class has no items yet.
  var body: some View {
    let templates = ItemCatalog.standard.templates(in: itemClass)
    DisclosureGroup(isExpanded: $isOpen) {
      ForEach(templates, id: \.self) { ItemRow($0, in: workspace) }
      if templates.isEmpty { Text(.itemsFollow).foregroundStyle(.secondary) }
    } label: {
      Text(itemClass.name)
    }
  }
}
