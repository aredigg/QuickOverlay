// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import SwiftUI

/// `ClipList` shows all recordings of a project.
///
/// ## Purpose
///
/// The user sees which videos are open, and in which order they are played. Everything about this
/// order can be changed here.
struct ClipList: View {
  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The list follows it, and tells it what is selected.
  @Bindable private var workspace: ProjectWorkspace

  /// `init(_:)` creates the list.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Holds the project.
  init(_ workspace: ProjectWorkspace) {
    self.workspace = workspace
  }

  /// `body` is one row for each recording.
  ///
  /// `some View`. Can be scrolled, and does this by itself if another recording is seen whose row
  /// is not. On an iPad, recordings are removed with the menu.
  var body: some View {
    ScrollViewReader { list in
      rows.onChange(of: [workspace.shown?.id, workspace.preview.visible?.request.clip]) {
        show(in: list)
      }
    }
    .contextMenu(forSelectionType: ProjectClip.ID.self) { ids in
      menu(for: ClipSelection(ids, in: workspace))
    }
    #if os(macOS)
      .onDeleteCommand(perform: removal)
    #endif
  }

  /// `show(in:)` scrolls to the recording that is seen.
  ///
  /// This happens when the recording is chosen, and once more when its first picture is there. If a
  /// project has just been opened, the rows do not have their places before that.
  ///
  /// - Parameter list: `ScrollViewProxy`. Scrolls the list.
  private func show(in list: ScrollViewProxy) {
    if let clip = workspace.shown?.id { list.scrollTo(clip) }
  }

  /// `rows` are the recordings, in the order of the project.
  ///
  /// `some View`. They can be selected and dragged.
  private var rows: some View {
    List(selection: $workspace.selection) {
      ForEach(workspace.project.snapshot.clips) { clip in
        ClipRow(clip, in: workspace).typeSelectEquivalent(Text(verbatim: ""))
      }
      .onMove { workspace.moveClips(at: RangeSet($0.rangeView), to: $1) }
    }
    .listStyle(.sidebar)
  }

  /// `removal` takes the selected recordings out of the project.
  ///
  /// `(() -> Void)?`. `nil` if nothing is selected. macOS then dims the command.
  private var removal: (() -> Void)? {
    guard !workspace.selected.isEmpty else { return nil }
    return { workspace.selected.remove() }
  }

  /// `menu(for:)` is what opens at the mouse.
  ///
  /// It has only commands that can be used, as in every Mac app.
  ///
  /// - Parameter clips: `ClipSelection`. The recordings below the mouse. Empty if it is below the
  ///   last one.
  /// - Returns: `some View`. The commands.
  @ViewBuilder private func menu(for clips: ClipSelection) -> some View {
    if clips.isEmpty {
      Button(.addVideos, systemImage: "plus") { workspace.chooseVideos() }
    } else {
      if clips.canBeJoined {
        Button(.joinVideos, systemImage: "arrow.trianglehead.merge", action: clips.join)
      }
      if clips.canBeSplit {
        Button(.splitIntoFiles, systemImage: "arrow.trianglehead.branch", action: clips.split)
      }
      if clips.canBeJoined || clips.canBeSplit { Divider() }
      Button(.remove, systemImage: "minus", action: clips.remove)
    }
  }
}
