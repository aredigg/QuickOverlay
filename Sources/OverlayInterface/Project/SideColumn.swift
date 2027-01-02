// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// `SideColumn` has the recordings at the top and the library below them.
///
/// ## Purpose
///
/// Both are needed while an overlay is made, so none of them hides the other. The user can move the
/// line between them, and a new window has it where it was moved last. The split view of SwiftUI
/// cannot be told where its line shall be.
struct SideColumn: View {
  /// `key` is the name under which the height is stored.
  ///
  /// `String`. In the settings of the app.
  private static let key = "recordingsHeight"

  /// `least` is how high each list is at least.
  ///
  /// `Double`. In points. Two recordings can be seen then.
  private static let least = 100.0

  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. Both lists follow it.
  private let workspace: ProjectWorkspace

  /// `height` is how high the user wants the recordings to be.
  ///
  /// `Double`. In points. Less is shown if the window is too low for it.
  @State private var height: Double

  /// `start` is the height when the user took hold of the line.
  ///
  /// `Double?`. In points. `nil` while nobody moves it.
  @State private var start: Double?

  /// `init(_:)` creates the column.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Holds the project.
  init(_ workspace: ProjectWorkspace) {
    self.workspace = workspace
    let stored = UserDefaults.standard.double(forKey: Self.key)
    height = stored >= Self.least ? stored : 180
  }

  /// `body` is both lists with a line between them.
  ///
  /// `some View`. Each list can be scrolled.
  var body: some View {
    GeometryReader { space in
      let most = max(Self.least, space.size.height - Self.least)
      let shown = min(height, most)
      VStack(spacing: 0) {
        ClipList(workspace).frame(height: shown)
        line(at: shown, upTo: most)
        LibraryList(workspace)
      }
    }
  }

  /// `line(at:upTo:)` is the line that can be moved.
  ///
  /// It is hard to hit a thin line, so a little more around it can be held too. As in other apps,
  /// it can also be moved while another window is at the front.
  ///
  /// - Parameters:
  ///   - shown: `Double`. How high the recordings are now, in points.
  ///   - most: `Double`. How high they can be.
  /// - Returns: `some View`. VoiceOver can move it too.
  private func line(at shown: Double, upTo most: Double) -> some View {
    Divider().overlay {
      Color.clear.frame(height: 9).contentShape(.rect)
        #if os(macOS)
          .pointerStyle(.frameResize(position: .bottom))
        #endif
        .gesture(
          DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { drag in
              let start = start ?? shown
              self.start = start
              height = min(max(start + drag.translation.height, Self.least), most)
            }
            .onEnded { _ in
              start = nil
              UserDefaults.standard.set(height, forKey: Self.key)
            }
        )
        .allowsWindowActivationEvents()
    }
    .zIndex(1)
    .accessibilityElement()
    .accessibilityLabel(Text(.heightOfRecordings))
    .accessibilityValue(Text(shown, format: .number.precision(.fractionLength(0))))
    .accessibilityAdjustableAction { direction in
      let step = direction == .increment ? 40.0 : -40
      height = min(max(shown + step, Self.least), most)
      UserDefaults.standard.set(height, forKey: Self.key)
    }
  }
}
