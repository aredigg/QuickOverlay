// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Observation
import OverlayModel
import Testing

@testable import OverlayInterface
@testable import QuickOverlay

/// `ListTests` guards that the list of recordings obeys the mouse, the keys and the menu bar.
///
/// The tests run inside the finished app.
@Suite(.timeLimit(.minutes(1))) @MainActor struct ListTests {
  /// `projects` opens and closes the projects of a test.
  ///
  /// `TestProjects`. Each test has its own.
  private let projects = TestProjects()

  /// `make()` creates a project with three videos, and waits until they are in the list.
  ///
  /// - Returns: `(ProjectDocument, NSWindow)`. The project and its window.
  /// - Throws: Errors from AVFoundation if a video cannot be created.
  private func make() async throws -> (ProjectDocument, NSWindow) {
    let project = try await projects.make(with: ["a.mp4", "b.mp4", "c.mp4"])
    return (project, try await projects.window(of: project, showing: 3))
  }

  /// `select(_:in:)` clicks rows, and waits until they are selected.
  ///
  /// - Parameters:
  ///   - rows: `[Int]`. The rows, counted from zero.
  ///   - project: `ProjectDocument`. The project.
  /// - Throws: `ExpectationFailedError` if macOS cannot make a click.
  private func select(_ rows: [Int], in project: ProjectDocument) async throws {
    let click = TestClick(in: try #require(project.windowForSheet))
    let clips = project.workspace.project.snapshot.clips
    for row in rows {
      try click.select(row: row)
      while !project.workspace.selection.contains(clips[row].id) {
        try await Task.sleep(for: .milliseconds(20))
      }
    }
  }

  /// `theSelectedVideoIsOpened()` fails if the window does not show the first video by itself, if a
  /// click does not show another one, or if the app has no right to play them.
  @Test func theSelectedVideoIsOpened() async throws {
    let (project, _) = try await make()
    let preview = project.workspace.preview
    let opens = { (name: String) in
      let names = Observations { (preview.next ?? preview.visible)?.name }
      for await opened in names where opened == name { return }
    }
    await opens("a")
    try await select([1], in: project)
    await opens("b")
  }

  /// `theSeenVideoIsInSight()` fails if the user has to search the list for the video that is seen,
  /// after the app has chosen it.
  ///
  /// This happens if an undone change brings back a video that was selected before, or if a project
  /// is opened again, and there are more videos than fit into the window.
  @Test func theSeenVideoIsInSight() async throws {
    let names = (10..<30).map { "\($0)" }
    let project = try await projects.make(with: names.map { $0 + ".mp4" })
    let window = try await projects.watch(project)
    let (workspace, list) = (project.workspace, try #require(window.list))
    let last = names.count - 1
    try await projects.wait(in: window) { workspace.preview.visible?.name == names[0] }
    try #require(!list.visibleRect.contains(list.rect(ofRow: last)))
    workspace.selection = [workspace.project.snapshot.clips[last].id]
    try await projects.wait(in: window) {
      list.selectedRowIndexes == [last] && list.visibleRect.contains(list.rect(ofRow: last))
    }
    try await projects.wait(in: window) { workspace.preview.visible?.name == names[last] }
    workspace.notePlace()
    let place = try await projects.save(project)
    project.close()
    let reopened = try await projects.watch(try await projects.open(place))
    let newList = try #require(reopened.list)
    try await projects.wait(in: reopened) {
      newList.numberOfRows > last && newList.visibleRect.contains(newList.rect(ofRow: last))
    }
  }

  /// `theListCanBeHidden()` fails if the command in the View menu does not give the whole window to
  /// the video, or if the list does not come back.
  @Test func theListCanBeHidden() async throws {
    let (_, window) = try await make()
    for isHidden in [true, false] {
      #expect(window.tryToPerform(#selector(NSSplitViewController.toggleSidebar(_:)), with: nil))
      while window.list?.isHiddenOrHasHiddenAncestor != isHidden {
        try await Task.sleep(for: .milliseconds(20))
      }
    }
  }

  /// `selectedVideosCanBeDeleted()` fails if the key for deleting, or the command in the Edit menu,
  /// does not remove the selected videos, or if it removes those that were selected before.
  ///
  /// If the app is busy for a moment, the key can come before the list has shown the last click.
  @Test func selectedVideosCanBeDeleted() async throws {
    let (project, window) = try await make()
    let clips = project.workspace.project.snapshot.clips
    try await select([0, 1], in: project)
    project.workspace.selection = [clips[0].id, clips[2].id]
    try TestClick(in: window).press(.delete)
    #expect(projects.names(in: project) == ["b"])
    try await select([0], in: project)
    #expect(window.firstResponder?.tryToPerform(#selector(NSText.delete(_:)), with: nil) == true)
    #expect(projects.names(in: project) == [])
  }

  /// `theMenuBarFollowsTheSelection()` fails if a command for videos does nothing, or if it can be
  /// chosen when there is nothing to do.
  @Test func theMenuBarFollowsTheSelection() async throws {
    let (project, _) = try await make()
    let commands = NSApplication.shared.mainMenu?.items.compactMap(\.submenu).flatMap(\.items)
    let actions = [
      #selector(ProjectDocument.moveVideosUp(_:)), #selector(ProjectDocument.moveVideosDown(_:)),
      #selector(ProjectDocument.joinVideos(_:)), #selector(ProjectDocument.splitVideos(_:)),
    ]
    let items = actions.compactMap { action in commands?.first { $0.action == action } }
    try #require(items.count == actions.count)
    #expect(items.map(project.validateUserInterfaceItem) == [false, false, false, false])
    try await select([0, 1], in: project)
    #expect(items.map(project.validateUserInterfaceItem) == [false, true, true, false])
    let steps = [(2, ["a", "c"]), (1, ["c", "a"]), (0, ["a", "c"]), (3, ["a", "b", "c"])]
    for (command, names) in steps {
      #expect(items.map(project.validateUserInterfaceItem)[command])
      #expect(NSApplication.shared.sendAction(actions[command], to: project, from: nil))
      #expect(projects.names(in: project) == names)
    }
  }

  /// `rowsCanBeDragged()` fails if the order of the videos cannot be changed with the mouse.
  @Test func rowsCanBeDragged() async throws {
    let (project, window) = try await make()
    #expect(try TestDrag(row: 0, to: 3, in: window).drop())
    #expect(projects.names(in: project) == ["b", "c", "a"])
    #expect(try TestDrag(row: 1, to: 0, in: window).drop())
    #expect(projects.names(in: project) == ["c", "b", "a"])
  }

  /// `theMenuAtTheMouseHasWhatIsNeeded()` fails if the menu that opens at the mouse offers
  /// something that cannot be done, or if it is for other videos than those below the mouse.
  @Test func theMenuAtTheMouseHasWhatIsNeeded() async throws {
    let (project, window) = try await make()
    let click = TestClick(in: window)
    #expect(try click.menu(at: 3) == ["Add Videos…"])
    #expect(try click.menu(at: 0) == ["Remove"])
    try await select([0, 1], in: project)
    #expect(try click.menu(at: 0) == ["Join Videos", "", "Remove"])
    #expect(try click.menu(at: 2) == ["Remove"])
  }
}
