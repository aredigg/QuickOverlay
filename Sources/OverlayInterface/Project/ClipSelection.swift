// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
public import OverlayModel
import Telemetry

/// `ClipSelection` is some recordings of a project, and what can be done with them.
///
/// ## Purpose
///
/// The menu bar, the keys, and the menu that opens at the mouse offer the same commands. Here it is
/// decided what is possible, so that all of them agree.
@MainActor public struct ClipSelection {
  /// `ids` stand for the recordings.
  ///
  /// `Set<ProjectClip.ID>`. Can contain some that are not in the project any more.
  private let ids: Set<ProjectClip.ID>

  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The commands change its project.
  private let workspace: ProjectWorkspace

  /// `init(_:in:)` prepares the commands.
  ///
  /// - Parameters:
  ///   - ids: `Set<ProjectClip.ID>`. The recordings.
  ///   - workspace: `ProjectWorkspace`. Holds the project.
  init(_ ids: Set<ProjectClip.ID>, in workspace: ProjectWorkspace) {
    self.ids = ids
    self.workspace = workspace
  }

  /// `clips` are the recordings that are in the project.
  ///
  /// `[ProjectClip]`. In the order in which they are played.
  private var clips: [ProjectClip] {
    workspace.project.snapshot.clips.filter { ids.contains($0.id) }
  }

  /// `rows` are the places of these recordings in the list.
  ///
  /// `RangeSet<Int>`. Counted from zero.
  private var rows: RangeSet<Int> {
    workspace.project.snapshot.clips.indices { ids.contains($0.id) }
  }

  /// `placeAbove` is where the recordings go if they are moved up.
  ///
  /// `Int?`. The row before which they will be. `nil` if the first one is at the top already.
  private var placeAbove: Int? {
    guard let first = rows.ranges.first?.lowerBound, first > 0 else { return nil }
    return first - 1
  }

  /// `placeBelow` is where the recordings go if they are moved down.
  ///
  /// `Int?`. The row before which they will be. `nil` if the last one is at the end already.
  private var placeBelow: Int? {
    let end = workspace.project.snapshot.clips.count
    guard let next = rows.ranges.last?.upperBound, next < end else { return nil }
    return next + 1
  }

  /// `isEmpty` tells whether there is nothing to do.
  ///
  /// `Bool`. `true` also if none of the recordings is in the project any more.
  public var isEmpty: Bool { clips.isEmpty }

  /// `canBeJoined` tells whether the recordings can be shown as one.
  ///
  /// `Bool`. `false` if there is only one, if a file is not open, and if the pictures are not
  /// equally large. An overlay that fits one of them would not fit the others.
  public var canBeJoined: Bool {
    let clips = clips
    let sizes = clips.flatMap(\.files).map { file in
      workspace.media.video(for: file)?.pictures?.picture.map { SIMD2($0.width, $0.height) }
    }
    guard clips.count > 1, let size = sizes[0] else { return false }
    return sizes.allSatisfy { $0 == size }
  }

  /// `canBeSplit` tells whether a recording has several files.
  ///
  /// `Bool`. `true` also if this is so for only one of them.
  public var canBeSplit: Bool { clips.contains { $0.files.count > 1 } }

  /// `canMoveUp` tells whether the recordings can be played earlier.
  ///
  /// `Bool`. `false` if the first one is at the top.
  public var canMoveUp: Bool { placeAbove != nil }

  /// `canMoveDown` tells whether the recordings can be played later.
  ///
  /// `Bool`. `false` if the last one is at the end.
  public var canMoveDown: Bool { placeBelow != nil }

  /// `moveUp()` puts the recordings before the one that is above them.
  ///
  /// They are next to each other afterwards, as if they had been dragged.
  public func moveUp() {
    if let placeAbove { workspace.moveClips(at: rows, to: placeAbove) }
  }

  /// `moveDown()` puts the recordings behind the one that is below them.
  ///
  /// They are next to each other afterwards, as if they had been dragged.
  public func moveDown() {
    if let placeBelow { workspace.moveClips(at: rows, to: placeBelow) }
  }

  /// `join()` makes one recording of them, if that is possible.
  ///
  /// It is still selected afterwards.
  public func join() {
    guard canBeJoined else { return }
    workspace.project.change(.joinVideos) { $0.join(ids) }
  }

  /// `split()` makes a recording of each file.
  ///
  /// All of them are selected afterwards, so that they can be joined again.
  public func split() {
    let files = Set(clips.flatMap(\.files))
    workspace.project.change(.splitIntoFiles) { $0.split(ids) }
    let parts = workspace.project.snapshot.clips.filter { !files.isDisjoint(with: $0.files) }
    workspace.selection = Set(parts.map(\.id))
  }

  /// `remove()` takes them out of the project.
  ///
  /// The files stay on the disk. If one of them is seen in the window, the next one takes its
  /// place, or the one before if it was the last.
  public func remove() {
    let all = workspace.project.snapshot.clips
    let place = all.firstIndex { $0.id == workspace.preview.clip } ?? 0
    let neighbors = all[place...] + all[..<place].reversed()
    workspace.project.change(.removeVideos(count: clips.count)) { project in
      project.clips.removeAll { ids.contains($0.id) }
    }
    workspace.preview.clip = neighbors.first { !ids.contains($0.id) }?.id
  }
}
