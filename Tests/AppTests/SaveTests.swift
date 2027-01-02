// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import MediaPipeline
import MovieContainer
import OverlayFoundation
import OverlayModel
import Testing

@testable import OverlayInterface
@testable import QuickOverlay

/// `SaveTests` guards the user's work in the finished app, where macOS decides when a project is
/// saved, and on which thread.
///
/// A project that is saved in the background can freeze the app. Such a test never ends, so the
/// time is limited.
@Suite(.timeLimit(.minutes(1))) @MainActor struct SaveTests {
  /// `projects` opens and closes the projects of a test.
  ///
  /// `TestProjects`. Each test has its own.
  private let projects = TestProjects()

  /// `aProjectComesBack()` fails if a project cannot be saved, if it is not the same after it is
  /// opened again, or if opening it is a reason to save it again.
  @Test func aProjectComesBack() async throws {
    let project = try await projects.make(with: ["a.mp4", "b.mp4"])
    let place = projects.folder.appending(path: "Trip.quickoverlay")
    #expect(project.isDocumentEdited)
    try await project.save(to: place, ofType: TestProjects.kind, for: .saveOperation)
    #expect(!project.isDocumentEdited && project.fileURL?.lastPathComponent == "Trip.quickoverlay")
    project.close()
    let reopened = try await projects.open(place)
    await projects.finish(reopened)
    #expect(projects.names(in: reopened) == ["a", "b"])
    #expect(reopened !== project && !reopened.hasUnautosavedChanges)
  }

  /// `thePlaceInAVideoComesBack(isQuitting:)` fails if the user has to look for the place in a
  /// video again after a project was closed, or after the app was quit.
  ///
  /// Watching a video alone must not save the project all the time.
  ///
  /// - Parameter isQuitting: `Bool`. If `true`, the whole app ends, and not only the project.
  /// - Throws: `any Error`. If the videos cannot be written, or the project cannot be saved.
  @Test(arguments: [false, true]) func thePlaceInAVideoComesBack(isQuitting: Bool) async throws {
    let project = try await projects.make(with: ["a.mp4", "b.mp4"])
    let window = try await projects.watch(project)
    let (workspace, place) = (project.workspace, try await projects.save(project))
    let clip = workspace.project.snapshot.clips[1]
    workspace.selection = [clip.id]
    try await projects.wait(in: window) { workspace.preview.visible?.name == "b" }
    workspace.playback.step(by: 4)
    try await projects.wait(in: window) { workspace.preview.visible?.screen.number == 4 }
    #expect(!project.hasUnautosavedChanges)
    if isQuitting {
      let delegate = try #require(NSApplication.shared.delegate as? AppDelegate)
      var isSaved = false
      #expect(!delegate.savePlaces { isSaved = true })
      while !isSaved { try await Task.sleep(for: .milliseconds(1)) }
      project.close()
    } else {
      window.performClose(nil)
      while projects.all.contains(project) { try await Task.sleep(for: .milliseconds(10)) }
    }
    let reopened = try await projects.open(place)
    try await projects.wait(in: try await projects.watch(reopened)) {
      reopened.workspace.preview.visible?.screen.number == 4
    }
    #expect(reopened.workspace.shown?.id == clip.id && !reopened.hasUnautosavedChanges)
  }

  /// `aLockedProjectIsClosedWithoutAQuestion()` fails if somebody who only watches the videos of a
  /// locked project has to decide what to do with its changes.
  @Test func aLockedProjectIsClosedWithoutAQuestion() async throws {
    let project = try await projects.make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let place = try await projects.save(project)
    let files = FileManager.default
    try files.setAttributes([.immutable: true], ofItemAtPath: place.path())
    defer { try? files.setAttributes([.immutable: false], ofItemAtPath: place.path()) }
    project.workspace.playback.step(by: 4)
    try await projects.wait(in: window) { project.workspace.preview.visible?.screen.number == 4 }
    window.performClose(nil)
    while projects.all.contains(project) {
      let question = window.attachedSheet?.contentView?.texts
      try #require(question == nil, "\(project.hasUnautosavedChanges)")
      try await Task.sleep(for: .milliseconds(10))
    }
    #expect(try projects.saved(at: place).clips.allSatisfy { $0.place == nil })
  }

  /// `changesAreSavedByThemselves()` fails if the user would have to remember to save, or if macOS
  /// saves something else than the present state.
  ///
  /// When the app ends, this cannot wait until the mouse button is released.
  @Test func changesAreSavedByThemselves() async throws {
    #expect(ProjectDocument.autosavesInPlace)
    let project = try await projects.make(with: ["a.mp4"])
    let place = try await projects.save(project)
    try await SmallVideo.write(["b.mp4"], to: projects.folder)
    project.workspace.add([projects.folder.appending(path: "b.mp4")])
    await projects.finish(project)
    #expect(project.hasUnautosavedChanges)
    project.isDragging = { true }
    try await project.autosave(withImplicitCancellability: false)
    #expect(
      try projects.saved(at: place) == project.workspace.project.snapshot
        && !project.isDocumentEdited)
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
    let project = try await projects.make(with: ["a.mp4"])
    let place = try await projects.save(project)
    var questions = 0
    project.isDragging = {
      questions += 1
      return questions == 1
    }
    project.workspace.project.change("Remove") { $0.clips = [] }
    while questions == 0 || project.hasUnautosavedChanges {
      try await Task.sleep(for: .milliseconds(10))
    }
    #expect(try questions == 2 && projects.saved(at: place).clips.isEmpty)
  }

  /// `workGoesOnWhileSaving()` fails if the app freezes when a project is changed and saved at the
  /// same moment, or if the change is lost.
  @Test func workGoesOnWhileSaving() async throws {
    let project = try await projects.make(with: ["a.mp4", "b.mp4"])
    let place = try await projects.save(project)
    for _ in 0..<10 {
      var isSaved: Bool?
      project.save(to: place, ofType: TestProjects.kind, for: .saveOperation) { error in
        isSaved = error == nil
      }
      project.workspace.project.change("Reverse") { $0.clips.reverse() }
      while isSaved == nil { await Task.yield() }
      #expect(isSaved == true)
    }
    try await project.autosave(withImplicitCancellability: false)
    #expect(try projects.saved(at: place) == project.workspace.project.snapshot)
  }

  /// `theWindowIsFreeWhileWriting()` fails if the window waits until a project is written.
  ///
  /// The project is so large that writing it takes longer than the moment for which macOS holds up
  /// every window afterwards.
  @Test func theWindowIsFreeWhileWriting() async throws {
    try FileManager.default.createDirectory(at: projects.folder, withIntermediateDirectories: true)
    let project = ProjectDocument()
    let file = MediaReference(
      projects.folder.appending(path: "a.mp4"), bookmark: nil,
      identity: MovieIdentity(size: 1, fingerprint: Data()))
    project.workspace.project.change("Add") { snapshot in
      snapshot.clips = (0..<100_000).map { _ in ProjectClip(file) }
    }
    let clock = ContinuousClock()
    let start = clock.now
    var last = start
    var free = Duration.zero
    var isSaved: Bool?
    project.save(
      to: projects.folder.appending(path: "Trip.quickoverlay"), ofType: TestProjects.kind,
      for: .saveToOperation
    ) { error in isSaved = error == nil }
    while isSaved == nil {
      await Task.yield()
      let now = clock.now
      if now - last < .milliseconds(10) { free += now - last }
      last = now
    }
    #expect(isSaved == true)
    #expect(free * 2 > last - start, "The window was free for \(free) of \(last - start).")
  }

  /// `aCopyIsAProjectOfItsOwn()` fails if the app freezes when a project is duplicated, or if the
  /// copy would be saved over the original.
  @Test func aCopyIsAProjectOfItsOwn() async throws {
    let project = try await projects.make(with: ["a.mp4"])
    _ = try await projects.save(project)
    let copy = try #require(try project.duplicate() as? ProjectDocument)
    projects.closeLater(copy)
    await projects.finish(copy)
    #expect(copy.fileURL == nil && projects.names(in: copy) == ["a"])
    copy.workspace.project.change("Remove") { $0.clips = [] }
    #expect(projects.names(in: project) == ["a"])
  }

  /// `earlierVersionsCanBeRestored()` fails if a project cannot go back to what was saved, or if
  /// videos are missing then that were removed before the project was opened.
  ///
  /// macOS first puts the earlier version in the place of the present one.
  @Test func earlierVersionsCanBeRestored() async throws {
    let project = try await projects.make(with: ["a.mp4", "b.mp4"])
    let earlier = ProjectFile(project.workspace.project.snapshot)
    project.workspace.project.change("Remove") { $0.clips.removeLast() }
    let place = try await projects.save(project)
    project.close()
    let reopened = try await projects.open(place)
    await projects.finish(reopened)
    #expect(projects.names(in: reopened) == ["a"])
    reopened.workspace.project.change("Remove") { $0.clips = [] }
    try earlier.package().write(to: place, options: .atomic, originalContentsURL: nil)
    try reopened.revert(toContentsOf: place, ofType: TestProjects.kind)
    await projects.finish(reopened)
    #expect(projects.names(in: reopened) == ["a", "b"] && reopened.undoManager?.canUndo == false)
  }

  /// `anEmptyWindowMakesRoom()` fails if the user must close the empty window from the start after
  /// opening a project, or if a window is closed in which something was done.
  @Test func anEmptyWindowMakesRoom() async throws {
    let project = try await projects.make(with: ["a.mp4"])
    let place = try await projects.save(project)
    project.close()
    let new = try (0..<3).map { _ in try projects.openNew() }
    for used in new.dropFirst() {
      used.workspace.project.change("Add") { $0.clips = project.workspace.project.snapshot.clips }
    }
    new[1].undoManager?.undo()
    new[2].workspace.project.change("Remove") { $0.clips = [] }
    let frame = new[0].windowForSheet?.frame
    let reopened = try await projects.open(place)
    #expect(new.map(projects.all.contains) == [false, true, true])
    #expect(reopened.windowForSheet?.frame == frame)
  }

  /// `unreadableProjectsAreExplained()` fails if the user does not learn why a project cannot be
  /// opened, and what to do.
  @Test func unreadableProjectsAreExplained() async throws {
    let place = projects.folder.appending(path: "Trip.quickoverlay")
    try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
    try Data(#"{ "version" : 1000 }"#.utf8).write(to: place.appending(path: "Project.json"))
    let error = await #expect(throws: (any Error).self) { _ = try await projects.open(place) }
    let shown = try #require(error) as NSError
    let explanation = try #require(ProjectFileError.newer.explanation)
    #expect(shown.localizedDescription.hasSuffix(String(localized: explanation.reason)))
    #expect(shown.localizedRecoverySuggestion == String(localized: explanation.advice))
  }
}
