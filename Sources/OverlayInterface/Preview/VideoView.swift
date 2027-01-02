// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import SwiftUI

/// `VideoView` is the content of the window that only shows the video.
///
/// ## Purpose
///
/// The user can watch the result in full screen or on another display, without making a file. The
/// bar for playing is only there while the mouse moves, as in other players.
public struct VideoView: View {
  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The same as in the window of the project.
  private let workspace: ProjectWorkspace

  /// `mouse` tells when the bar is needed.
  ///
  /// `MouseRest`. Of this window.
  @State private var mouse = MouseRest()

  /// `init(_:)` creates the view.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Holds the project.
  public init(_ workspace: ProjectWorkspace) {
    self.workspace = workspace
  }

  /// `body` is the video with the bar on its lower edge.
  ///
  /// `some View`. Fills the window. The mouse is hidden together with the bar.
  public var body: some View {
    PreviewArea(workspace, isSecond: true)
      .overlay(alignment: .bottom) {
        if mouse.isOver {
          PlaybackBar(workspace.playback)
            .frame(maxWidth: 800)
            .glassEffect(in: .rect(cornerRadius: 16))
            .padding(24)
            .onHover { mouse.isNeeded = $0 }
            .transition(.opacity)
        }
      }
      .animation(.default, value: mouse.isOver)
      .onContinuousHover { phase in
        if case .active = phase { mouse.move() } else { mouse.leave() }
      }
      #if os(macOS)
        .pointerVisibility(mouse.isOver ? .automatic : .hidden)
      #endif
      .ignoresSafeArea()
      .environment(\.colorScheme, .dark)
  }
}
