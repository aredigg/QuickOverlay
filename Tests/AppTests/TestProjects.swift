// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Observation
import OverlayModel
import Testing

@testable import OverlayInterface
@testable import QuickOverlay

/// `TestProjects` opens projects as the user does, and leaves nothing behind.
///
/// ## Purpose
///
/// Most tests inside the app need projects with real videos. Keep one of these as long as a test
/// runs. Then its projects are closed, and its files are deleted. The scheme of the project runs
/// these tests one after the other, because they share one app.
@MainActor final class TestProjects {
  /// `kind` is the type of a project.
  ///
  /// `String`. As it is written in the description of the app.
  static let kind = "com.jackalworks.quickoverlay.project"

  /// `folder` is the place for the files of a test.
  ///
  /// `URL`. Does not exist until something is written into it. The app may always use its own
  /// folder for temporary files.
  let folder = URL.temporaryDirectory.appending(path: "AppTests-\(UUID().uuidString)")

  /// `opened` give the projects that belong to the test.
  ///
  /// `[() -> NSDocument?]`. They are closed at the end. `nil` for those that the test has closed.
  private var opened: [() -> NSDocument?] = []

  /// `deinit` closes the projects and deletes the files.
  isolated deinit {
    for document in opened { document()?.close() }
    try? FileManager.default.removeItem(at: folder)
  }

  /// `all` are all open projects, also those that were open before the test.
  ///
  /// `[ProjectDocument]`. The oldest one first.
  var all: [ProjectDocument] {
    NSDocumentController.shared.documents.compactMap { $0 as? ProjectDocument }
  }

  /// `closeLater(_:)` closes a project when the test is over.
  ///
  /// - Parameter project: `NSDocument`. Can leave memory before, if the test closes it itself.
  func closeLater(_ project: NSDocument) {
    opened.append { [weak project] in project }
  }

  /// `openNew()` does what the command "New Project" does.
  ///
  /// - Returns: `ProjectDocument`. The new project. Its window is open.
  /// - Throws: `ExpectationFailedError` if there is no new project.
  func openNew() throws -> ProjectDocument {
    let before = all
    NSDocumentController.shared.newDocument(nil)
    let project = try #require(all.first { !before.contains($0) })
    closeLater(project)
    return project
  }

  /// `make(with:)` creates a project with videos.
  ///
  /// - Parameter names: `[String]`. The names of the videos, which are created too.
  /// - Returns: `ProjectDocument`. Not saved yet. All videos are open.
  /// - Throws: Errors from AVFoundation if a video cannot be created.
  func make(with names: [String]) async throws -> ProjectDocument {
    try await SmallVideo.write(names, to: folder)
    let project = try openNew()
    project.workspace.add(names.map { folder.appending(path: $0) })
    await finish(project)
    return project
  }

  /// `save(_:)` saves a project as the user does.
  ///
  /// - Parameter project: `ProjectDocument`. The project.
  /// - Returns: `URL`. Where it is.
  /// - Throws: The error that the user would see.
  func save(_ project: ProjectDocument) async throws -> URL {
    let place = folder.appending(path: "Trip.quickoverlay")
    try await project.save(to: place, ofType: Self.kind, for: .saveOperation)
    return place
  }

  /// `open(_:)` opens a project that was saved.
  ///
  /// - Parameter place: `URL`. Where it is.
  /// - Returns: `ProjectDocument`. Its videos may not be open yet.
  /// - Throws: The error that the user would see.
  func open(_ place: URL) async throws -> ProjectDocument {
    let controller = NSDocumentController.shared
    let (document, _) = try await controller.openDocument(withContentsOf: place, display: true)
    closeLater(document)
    return try #require(document as? ProjectDocument)
  }

  /// `finish(_:)` waits until nothing is being opened in a project any more.
  ///
  /// - Parameter project: `ProjectDocument`. The project.
  func finish(_ project: ProjectDocument) async {
    let media = project.workspace.media
    for await isReady in Observations({ media.progress == nil }) where isReady { return }
  }

  /// `window(of:showing:)` waits until the list of a project shows a certain number of recordings.
  ///
  /// - Parameters:
  ///   - project: `ProjectDocument`. The project.
  ///   - count: `Int`. How many recordings there will be.
  /// - Returns: `NSWindow`. The window with the list.
  /// - Throws: `CancellationError` if it takes too long.
  func window(of project: ProjectDocument, showing count: Int) async throws -> NSWindow {
    let window = try #require(project.windowForSheet)
    while window.list?.numberOfRows != count { try await Task.sleep(for: .milliseconds(20)) }
    return window
  }

  /// `watch(_:)` waits until the video of a project is really seen.
  ///
  /// macOS only asks for the pictures of a video if somebody could see them. So a small corner of
  /// the window comes in front of everything else. The app does not remember this place.
  ///
  /// From now on, the app has no symbol in the Dock. Only the windows of such apps are also seen if
  /// another app fills the whole display.
  ///
  /// - Parameter project: `ProjectDocument`. The project.
  /// - Returns: `NSWindow`. Its window. The list has the keyboard.
  /// - Throws: An error that only cancels the test if nothing can be seen now, as in
  ///   ``wait(in:until:)``.
  func watch(_ project: ProjectDocument) async throws -> NSWindow {
    let window = try #require(project.windowForSheet)
    let screen = try #require(NSScreen.main).frame
    NSApplication.shared.setActivationPolicy(.accessory)
    window.setFrameAutosaveName("")
    window.level = .screenSaver
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    window.setFrameOrigin(NSPoint(x: screen.maxX - 16, y: screen.minY - window.frame.height))
    window.orderFrontRegardless()
    try await wait(in: window) { project.workspace.preview.visible != nil }
    #expect(window.makeFirstResponder(window.list))
    return window
  }

  /// `wait(in:until:)` waits for a picture of a video.
  ///
  /// - Parameters:
  ///   - window: `NSWindow`. Where the picture will be seen.
  ///   - isSeen: `() -> Bool`. Tells whether it has come.
  /// - Throws: An error that only cancels the test if nothing can be seen for five seconds, because
  ///   the display is asleep, or because the Mac is locked.
  func wait(in window: NSWindow, until isSeen: () -> Bool) async throws {
    var end = ContinuousClock.now + .seconds(5)
    while !isSeen() {
      if window.occlusionState.contains(.visible) { end = .now + .seconds(5) }
      if ContinuousClock.now > end { try Test.cancel("Nothing can be seen on this Mac now.") }
      try await Task.sleep(for: .milliseconds(20))
    }
  }

  /// `names(in:)` lists the recordings of a project that are open.
  ///
  /// - Parameter project: `ProjectDocument`. The project.
  /// - Returns: `[String]`. Their names, in the order of the project.
  func names(in project: ProjectDocument) -> [String] {
    let workspace = project.workspace
    return workspace.project.snapshot.clips
      .filter { $0.files.allSatisfy { workspace.media.video(for: $0) != nil } }
      .map(\.name)
  }

  /// `saved(at:)` reads what is on the disk.
  ///
  /// - Parameter place: `URL`. Where the project is.
  /// - Returns: `ProjectSnapshot`. The project.
  /// - Throws: `ProjectFileError` if it cannot be read.
  func saved(at place: URL) throws -> ProjectSnapshot {
    try ProjectFile(FileWrapper(url: place, options: .immediate)).project
  }
}
