// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import SwiftUI

/// `LibraryList` lists everything that can be put on a video.
///
/// ## Purpose
///
/// Each class is a field that the user can close, and each item is a row in it. Classes without
/// items are there too, so that the user can see what is going to come.
struct LibraryList: View {
  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The pictures of the items follow its video.
  private let workspace: ProjectWorkspace

  /// `init(_:)` creates the list.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Holds the project.
  init(_ workspace: ProjectWorkspace) {
    self.workspace = workspace
  }

  /// `body` is one field below the other.
  ///
  /// `some View`. Can be scrolled.
  var body: some View {
    List {
      Section(.library) {
        ForEach(ItemClass.allCases, id: \.self) { LibraryField(of: $0, in: workspace) }
      }
    }
    .listStyle(.sidebar)
  }
}
