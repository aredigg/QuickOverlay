// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import Observation
public import OverlayFoundation
import Synchronization

/// `OverlayProject` is the project that the user works on in one window.
///
/// ## Purpose
///
/// The single place where a project changes. Everything that is shown follows it, and every change
/// can be undone.
@Observable @MainActor public final class OverlayProject {
  /// `state` holds the project.
  ///
  /// `Mutex<ProjectSnapshot>`. Saving takes it from here on another thread.
  private nonisolated let state = Mutex(ProjectSnapshot())

  /// `undoManager` remembers the changes.
  ///
  /// `UndoManager`. The window and its document use it too.
  @ObservationIgnored public private(set) lazy var undoManager = UndoManager()

  /// `noteRelocation` is told when files were found at another place.
  ///
  /// `() -> Void`. The new places should be saved, although the user has not changed anything.
  @ObservationIgnored public var noteRelocation: () -> Void = {}

  /// `relocated` are the files that were found at another place.
  ///
  /// `[MediaReference.ID: MediaReference]`. States from before do not know them.
  @ObservationIgnored private var relocated: [MediaReference.ID: MediaReference] = [:]

  /// `hasNewPlaces` tells if the user has seen something else since the project was opened.
  ///
  /// `Bool`. This alone is no reason to save the project at once. It is enough when it is closed.
  public private(set) var hasNewPlaces = false

  /// `snapshot` is the current state.
  ///
  /// `ProjectSnapshot`. Everything that is saved. It can be read on any thread.
  public nonisolated var snapshot: ProjectSnapshot {
    access(keyPath: \.snapshot)
    return state.withLock(\.self)
  }

  /// `draft` is how the items look while the user is moving something.
  ///
  /// `[OverlayItem]?`. Shown, but not saved, and not a step that can be undone. `nil` if nothing is
  /// being moved.
  public var draft: [OverlayItem]?

  /// `items` are the items as they are seen now.
  ///
  /// `[OverlayItem]`. From back to front.
  public var items: [OverlayItem] { draft ?? snapshot.items }

  /// `layout(in:)` tells where the items are on a picture.
  ///
  /// - Parameter space: `SIMD2<Double>`. The width and height of the picture, in units of 1/1080 of
  ///   its shorter side.
  /// - Returns: `ItemLayout`. Of the items as they are seen now.
  public func layout(in space: SIMD2<Double>) -> ItemLayout {
    ItemLayout(items, in: space, cells: snapshot.gridCells ?? PlacementGrid.standard)
  }

  /// `init()` creates an empty project.
  public nonisolated init() {}

  /// `restore(_:)` sets the state that was saved.
  ///
  /// There is nothing to undo afterwards, because the user has not changed anything.
  ///
  /// - Parameter snapshot: `ProjectSnapshot`. Everything that is saved.
  public nonisolated func restore(_ snapshot: ProjectSnapshot) {
    withMutation(keyPath: \.snapshot) { state.withLock { $0 = snapshot } }
  }

  /// `relocate(_:)` notes where files are now, which cannot be undone.
  ///
  /// The project may be an earlier version that was restored. It then gets the places that were
  /// noted before, too.
  ///
  /// - Parameter files: `[MediaReference]`. Each one takes the place of the one with the same
  ///   identifier.
  func relocate(_ files: [MediaReference] = []) {
    for file in files { relocated[file.id] = file }
    var next = snapshot
    next.replace(relocated)
    guard next != snapshot else { return }
    restore(next)
    noteRelocation()
  }

  /// `note(_:at:)` notes what the user sees, which cannot be undone.
  ///
  /// - Parameters:
  ///   - clip: `ProjectClip.ID`. The recording. Nothing happens if it is not there any more.
  ///   - place: `VideoTime`. When the picture appears.
  public func note(_ clip: ProjectClip.ID, at place: VideoTime) {
    var next = snapshot
    guard let index = next.clips.firstIndex(where: { $0.id == clip }) else { return }
    next.clips[index].place = place.nanoseconds > 0 ? place : nil
    next.seen = index > 0 ? clip : nil
    guard next != snapshot else { return }
    restore(next)
    hasNewPlaces = true
  }

  /// `change(_:_:)` changes the project.
  ///
  /// The user can undo it in one step, however much it is. If nothing is different afterwards,
  /// there is nothing to undo.
  ///
  /// - Parameters:
  ///   - name: `LocalizedStringResource`. What the user did. The menu shows it after "Undo".
  ///   - edit: `(inout ProjectSnapshot) -> Void`. Makes the change.
  public func change(_ name: LocalizedStringResource, _ edit: (inout ProjectSnapshot) -> Void) {
    var next = snapshot
    edit(&next)
    guard next != snapshot else { return }
    replace(with: next, name)
  }

  /// `replace(with:_:)` sets another state, and remembers the one before it.
  ///
  /// Undoing calls this too. What it remembers then is used for redoing.
  ///
  /// Each time is a step of its own, which ends here. macOS would otherwise end it only with the
  /// next click, and would not know until then that there is something to save.
  ///
  /// - Parameters:
  ///   - next: `ProjectSnapshot`. The new state.
  ///   - name: `LocalizedStringResource`. What the user did.
  private func replace(with next: ProjectSnapshot, _ name: LocalizedStringResource) {
    let previous = snapshot
    draft = nil
    var next = next
    next.replace(relocated)
    next.keepPlaces(of: previous)
    let groupsByEvent = undoManager.groupsByEvent
    undoManager.groupsByEvent = false
    undoManager.beginUndoGrouping()
    undoManager.registerUndo(withTarget: self) { $0.replace(with: previous, name) }
    undoManager.setActionName(name)
    restore(next)
    undoManager.endUndoGrouping()
    undoManager.groupsByEvent = groupsByEvent
  }
}
