// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayFoundation
import OverlayInterface
import OverlayModel
import Testing

@testable import QuickOverlay

/// `SaveTests` guards the user's work in the finished app, where macOS decides when a project is
/// saved, and on which thread.
///
/// A project that is saved in the background can freeze the app. Such a test never ends, so the
/// time is limited.
@Suite(.serialized, .timeLimit(.minutes(1))) @MainActor final class SaveTests {
  /// `kind` is the type of a project.
  ///
  /// `String`. As it is written in the description of the app.
  private static let kind = "com.jackalworks.quickoverlay.project"

  /// `folder` holds the videos and projects of a test.
  ///
  /// `URL`. The app may always use its own folder for temporary files.
  private let folder = URL.temporaryDirectory.appending(path: "SaveTests-\(UUID().uuidString)")

  /// `opened` are the projects that a test has opened.
  ///
  /// `[NSDocument]`. They are closed at the end.
  private var opened: [NSDocument] = []

  /// `deinit` closes the projects and removes the files.
  isolated deinit {
    for document in opened { document.close() }
    try? FileManager.default.removeItem(at: folder)
  }

  /// `makeProject(with:)` creates a project with videos.
  ///
  /// - Parameter names: `[String]`. The names of the videos, which are created too.
  /// - Returns: `ProjectDocument`. Not saved yet.
  /// - Throws: Errors from AVFoundation if a video cannot be created.
  private func makeProject(with names: [String]) async throws -> ProjectDocument {
    try await SmallVideo.write(names, to: folder)
    let controller = NSDocumentController.shared
    let document = try controller.openUntitledDocumentAndDisplay(true)
    opened.append(document)
    let project = try #require(document as? ProjectDocument)
    project.workspace.add(names.map { folder.appending(path: $0) })
    await finish(project)
    return project
  }

  /// `finish(_:)` waits until all videos of a project are open.
  ///
  /// - Parameter project: `ProjectDocument`. The project.
  private func finish(_ project: ProjectDocument) async {
    let media = project.workspace.media
    for await isReady in Observations({ media.progress == nil }) where isReady { return }
  }

  /// `open(_:)` opens a project that was saved.
  ///
  /// - Parameter place: `URL`. Where it is.
  /// - Returns: `ProjectDocument`. Its videos may not be open yet.
  /// - Throws: The error that the user would see.
  private func open(_ place: URL) async throws -> ProjectDocument {
    let controller = NSDocumentController.shared
    let (document, _) = try await controller.openDocument(withContentsOf: place, display: true)
    opened.append(document)
    return try #require(document as? ProjectDocument)
  }

  /// `names(in:)` lists the recordings of a project that are open.
  ///
  /// - Parameter project: `ProjectDocument`. The project.
  /// - Returns: `[String]`. Their names, in the order of the project.
  private func names(in project: ProjectDocument) -> [String] {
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
  private func saved(at place: URL) throws -> ProjectSnapshot {
    try ProjectFile(FileWrapper(url: place, options: .immediate)).project
  }

  /// `aProjectComesBack()` fails if a project cannot be saved, or if it is not the same after it is
  /// opened again.
  @Test func aProjectComesBack() async throws {
    let project = try await makeProject(with: ["a.mp4", "b.mp4"])
    let place = folder.appending(path: "Trip.quickoverlay")
    #expect(project.isDocumentEdited)
    try await project.save(to: place, ofType: Self.kind, for: .saveOperation)
    #expect(!project.isDocumentEdited && project.fileURL?.lastPathComponent == "Trip.quickoverlay")
    project.close()
    let reopened = try await open(place)
    #expect(reopened !== project && !reopened.isDocumentEdited)
    await finish(reopened)
    #expect(names(in: reopened) == ["a", "b"])
  }

  /// `changesAreSavedByThemselves()` fails if the user would have to remember to save, or if macOS
  /// saves something else than the present state.
  ///
  /// When the app ends, this cannot wait until the mouse button is released.
  @Test func changesAreSavedByThemselves() async throws {
    #expect(ProjectDocument.autosavesInPlace)
    let project = try await makeProject(with: ["a.mp4"])
    let place = folder.appending(path: "Trip.quickoverlay")
    try await project.save(to: place, ofType: Self.kind, for: .saveOperation)
    try await SmallVideo.write(["b.mp4"], to: folder)
    project.workspace.add([folder.appending(path: "b.mp4")])
    await finish(project)
    #expect(project.hasUnautosavedChanges)
    project.isDragging = { true }
    try await project.autosave(withImplicitCancellability: false)
    #expect(try saved(at: place) == project.workspace.project.snapshot && !project.isDocumentEdited)
  }

  /// `nothingStopsWhileDragging()` fails if something that follows the mouse stops for a moment
  /// because the project is being saved, or if the project is not saved after that.
  ///
  /// macOS decides itself when it saves. Here it waits for one second instead of fifteen.
  @Test func nothingStopsWhileDragging() async throws {
    let controller = NSDocumentController.shared
    let delay = controller.autosavingDelay
    controller.autosavingDelay = 1
    defer { controller.autosavingDelay = delay }
    let project = try await makeProject(with: ["a.mp4"])
    let place = folder.appending(path: "Trip.quickoverlay")
    try await project.save(to: place, ofType: Self.kind, for: .saveOperation)
    var questions = 0
    project.isDragging = {
      questions += 1
      return questions == 1
    }
    project.workspace.project.change("Remove") { $0.clips = [] }
    while questions == 0 || project.hasUnautosavedChanges {
      try await Task.sleep(for: .milliseconds(10))
    }
    #expect(try questions == 2 && saved(at: place).clips.isEmpty)
  }

  /// `workGoesOnWhileSaving()` fails if the app freezes when a project is changed and saved at the
  /// same moment, or if the change is lost.
  @Test func workGoesOnWhileSaving() async throws {
    let project = try await makeProject(with: ["a.mp4", "b.mp4"])
    let place = folder.appending(path: "Trip.quickoverlay")
    try await project.save(to: place, ofType: Self.kind, for: .saveOperation)
    for _ in 0..<10 {
      var isSaved = false
      project.save(to: place, ofType: Self.kind, for: .saveOperation) { error in
        #expect(error == nil)
        isSaved = true
      }
      project.workspace.project.change("Reverse") { $0.clips.reverse() }
      while !isSaved { await Task.yield() }
    }
    try await project.autosave(withImplicitCancellability: false)
    #expect(try saved(at: place) == project.workspace.project.snapshot)
  }

  /// `theWindowIsFreeWhileWriting()` fails if the window waits until a project is written.
  ///
  /// The project is so large that writing it takes longer than the moment for which macOS holds up
  /// every window afterwards.
  @Test func theWindowIsFreeWhileWriting() async throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let project = ProjectDocument()
    let file = MediaReference(folder.appending(path: "a.mp4"), bookmark: nil)
    project.workspace.project.change("Add") { snapshot in
      snapshot.clips = (0..<100_000).map { _ in ProjectClip(file) }
    }
    let clock = ContinuousClock()
    let start = clock.now
    var last = start
    var free = Duration.zero
    var isSaved = false
    project.save(
      to: folder.appending(path: "Trip.quickoverlay"), ofType: Self.kind, for: .saveToOperation
    ) { error in
      #expect(error == nil)
      isSaved = true
    }
    while !isSaved {
      await Task.yield()
      let now = clock.now
      if now - last < .milliseconds(10) { free += now - last }
      last = now
    }
    #expect(free * 2 > last - start, "The window was free for \(free) of \(last - start).")
  }

  /// `aCopyIsAProjectOfItsOwn()` fails if the app freezes when a project is duplicated, or if the
  /// copy would be saved over the original.
  @Test func aCopyIsAProjectOfItsOwn() async throws {
    let project = try await makeProject(with: ["a.mp4"])
    let place = folder.appending(path: "Trip.quickoverlay")
    try await project.save(to: place, ofType: Self.kind, for: .saveOperation)
    let copy = try #require(try project.duplicate() as? ProjectDocument)
    opened.append(copy)
    await finish(copy)
    #expect(copy.fileURL == nil && names(in: copy) == ["a"])
    copy.workspace.project.change("Remove") { $0.clips = [] }
    #expect(names(in: project) == ["a"])
  }

  /// `earlierVersionsCanBeRestored()` fails if a project cannot go back to what was saved, or if
  /// videos are missing then that were removed before the project was opened.
  ///
  /// macOS first puts the earlier version in the place of the present one.
  @Test func earlierVersionsCanBeRestored() async throws {
    let project = try await makeProject(with: ["a.mp4", "b.mp4"])
    let earlier = ProjectFile(project.workspace.project.snapshot)
    project.workspace.project.change("Remove") { $0.clips.removeLast() }
    let place = folder.appending(path: "Trip.quickoverlay")
    try await project.save(to: place, ofType: Self.kind, for: .saveOperation)
    project.close()
    let reopened = try await open(place)
    await finish(reopened)
    #expect(names(in: reopened) == ["a"])
    reopened.workspace.project.change("Remove") { $0.clips = [] }
    try earlier.package().write(to: place, options: .atomic, originalContentsURL: nil)
    try reopened.revert(toContentsOf: place, ofType: Self.kind)
    await finish(reopened)
    #expect(names(in: reopened) == ["a", "b"] && reopened.undoManager?.canUndo == false)
  }

  /// `anEmptyWindowMakesRoom()` fails if the user must close the empty window from the start after
  /// opening a project, or if a window is closed in which something was done.
  @Test func anEmptyWindowMakesRoom() async throws {
    let project = try await makeProject(with: ["a.mp4"])
    let place = folder.appending(path: "Trip.quickoverlay")
    try await project.save(to: place, ofType: Self.kind, for: .saveOperation)
    project.close()
    let controller = NSDocumentController.shared
    let new = try (0..<3).map { _ in
      try #require(controller.openUntitledDocumentAndDisplay(true) as? ProjectDocument)
    }
    opened += new
    for used in new.dropFirst() {
      used.workspace.project.change("Add") { $0.clips = project.workspace.project.snapshot.clips }
    }
    new[1].undoManager?.undo()
    new[2].workspace.project.change("Remove") { $0.clips = [] }
    let frame = new[0].windowForSheet?.frame
    let reopened = try await open(place)
    #expect(new.map(controller.documents.contains) == [false, true, true])
    #expect(reopened.windowForSheet?.frame == frame)
  }

  /// `unreadableProjectsAreExplained()` fails if the user does not learn why a project cannot be
  /// opened, and what to do.
  @Test func unreadableProjectsAreExplained() async throws {
    let place = folder.appending(path: "Trip.quickoverlay")
    try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
    try Data(#"{ "version" : 1000 }"#.utf8).write(to: place.appending(path: "Project.json"))
    let error = await #expect(throws: (any Error).self) { try await self.open(place) }
    let shown = try #require(error) as NSError
    let explanation = try #require(ProjectFileError.newer.explanation)
    #expect(shown.localizedDescription.hasSuffix(String(localized: explanation.reason)))
    #expect(shown.localizedRecoverySuggestion == String(localized: explanation.advice))
  }
}
