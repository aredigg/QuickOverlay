// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import Observation

/// `OverlayProject` is the project that the user works on in one window.
///
/// ## Purpose
///
/// The single place where a project changes. Everything that is shown follows it, and every change
/// can be undone.
@Observable @MainActor public final class OverlayProject {
  /// `snapshot` is the current state.
  ///
  /// `ProjectSnapshot`. Everything that is saved.
  public private(set) var snapshot = ProjectSnapshot()

  /// `undoManager` remembers the changes.
  ///
  /// `UndoManager?`. The one that belongs to the window. `nil` if nothing can be undone.
  private let undoManager: UndoManager?

  /// `init(undoManager:)` creates an empty project.
  ///
  /// - Parameter undoManager: `UndoManager?`. Remembers the changes. `nil` if none can be undone.
  public init(undoManager: UndoManager?) {
    self.undoManager = undoManager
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
  /// - Parameters:
  ///   - next: `ProjectSnapshot`. The new state.
  ///   - name: `LocalizedStringResource`. What the user did.
  private func replace(with next: ProjectSnapshot, _ name: LocalizedStringResource) {
    let previous = snapshot
    undoManager?.registerUndo(withTarget: self) { $0.replace(with: previous, name) }
    undoManager?.setActionName(name)
    snapshot = next
  }
}
