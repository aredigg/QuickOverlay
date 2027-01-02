// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
public import SwiftUI
import UniformTypeIdentifiers

/// `ProjectView` is the content of a window.
///
/// ## Purpose
///
/// Shows the project that the user works on, and takes the videos that are dropped anywhere on it.
public struct ProjectView: View {
  /// `workspace` is what the window shows.
  ///
  /// `ProjectWorkspace`. The menu bar can change it too.
  @Bindable private var workspace: ProjectWorkspace

  /// `isReceiving` tells whether something is held over the window that could be dropped.
  ///
  /// `Bool`. A frame is shown meanwhile.
  @State private var isReceiving = false

  /// `init(_:)` creates the view.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. What the window shows.
  public init(_ workspace: ProjectWorkspace) {
    self.workspace = workspace
  }

  /// `body` is the list of videos with one of them beside it, or a hint that there is none.
  ///
  /// `some View`. Fills the window, which cannot be made smaller than this needs.
  public var body: some View {
    content
      .frame(minWidth: 800, maxWidth: .infinity, minHeight: 500, maxHeight: .infinity)
      .task(id: workspace.request) { await workspace.preview.show(workspace.shown) }
      .overlay(alignment: .bottom) { OpeningView(workspace.media) }
      .overlay { if isReceiving { DropFrame() } }
      .dropDestination(for: URL.self) { places, _ in workspace.add(places) }
      .onDropSessionUpdated { session in
        isReceiving = [.entering, .active].contains(session.phase)
        if session.phase == .dataTransferCompleted { workspace.isExpectingFiles = true }
      }
      .toolbar {
        Button(.addVideos, systemImage: "plus") { workspace.chooseVideos() }
        if !workspace.project.snapshot.clips.isEmpty {
          PlacementPicker(workspace.editor)
          Button(.information, systemImage: "sidebar.trailing") { workspace.switchInformation() }
        }
      }
      .fileImporter(
        isPresented: $workspace.isChoosingVideos,
        allowedContentTypes: ProjectMedia.kinds + [.folder],
        allowsMultipleSelection: workspace.wanted == nil
      ) { result in
        if let places = try? result.get() { workspace.use(places) }
      }
      .fileDialogMessage(message)
      .fileDialogConfirmationLabel(workspace.wanted == nil ? Text(.add) : nil)
      .fileDialogDefaultDirectory(workspace.wanted?.place.deletingLastPathComponent())
      .sheet(isPresented: isExplaining) {
        RejectedFilesView(workspace.media.rejected)
      }
  }

  /// `content` is what the window shows most of the time.
  ///
  /// `some View`. Changes when the first video is added, and when the last one is gone.
  @ViewBuilder private var content: some View {
    let isOpening = workspace.media.progress != nil
    if workspace.project.snapshot.clips.isEmpty {
      NoVideoView { workspace.chooseVideos() }
        .opacity(isOpening ? 0 : 1)
        .animation(.default.delay(isOpening ? 0.5 : 0), value: isOpening)
    } else {
      NavigationSplitView {
        SideColumn(workspace).modifier(RememberedWidth(.list))
      } detail: {
        VStack(spacing: 0) {
          PreviewArea(workspace)
          PlaybackBar(workspace.playback)
          if workspace.timeline.isShown { RecordingTimelineView(workspace) }
        }
        .frame(minWidth: 320)
        .inspector(isPresented: $workspace.isInformationShown) {
          InformationPanel(workspace).modifier(RememberedWidth(.information))
        }
      }
    }
  }

  /// `message` tells what to choose in the panel with files.
  ///
  /// `Text`. Names the missing video, if the user looks for one.
  private var message: Text {
    guard let wanted = workspace.wanted else { return Text(.chooseVideos) }
    return Text(.locateVideo(name: wanted.place.lastPathComponent))
  }

  /// `isExplaining` tells whether there are files that could not be used.
  ///
  /// `Binding<Bool>`. When the message is closed, the files are forgotten.
  private var isExplaining: Binding<Bool> {
    Binding {
      !workspace.media.rejected.isEmpty
    } set: { isShown in
      if !isShown { workspace.media.rejected = [] }
    }
  }
}
