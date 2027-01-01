// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import MovieContainer
import OverlayFoundation
import OverlayModel
import Testing

@testable import OverlayInterface
@testable import QuickOverlay

/// `MissingVideoTests` guards that a project finds its videos again, and that the user can help if
/// it does not.
///
/// The tests run inside the finished app.
@Suite(.timeLimit(.minutes(1))) @MainActor struct MissingVideoTests {
  /// `projects` opens and closes the projects of a test.
  ///
  /// `TestProjects`. Each test has its own.
  private let projects = TestProjects()

  /// `backup` holds copies of all videos.
  ///
  /// `URL`. No project knows them.
  private var backup: URL { projects.folder.appending(path: "Backup") }

  /// `loseVideos(_:)` saves a project, and deletes its videos before it is opened again.
  ///
  /// - Parameter names: `[String]`. The names of the videos.
  /// - Returns: `ProjectDocument`. The project after it was opened again.
  /// - Throws: Errors from the Mac if a file cannot be written.
  private func loseVideos(_ names: [String]) async throws -> ProjectDocument {
    let project = try await projects.make(with: names)
    let place = try await projects.save(project)
    project.close()
    try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
    for name in names {
      let video = projects.folder.appending(path: name)
      try FileManager.default.copyItem(at: video, to: backup.appending(path: name))
      try FileManager.default.removeItem(at: video)
    }
    let reopened = try await projects.open(place)
    await projects.finish(reopened)
    #expect(reopened.workspace.media.missingFiles.count == names.count)
    return reopened
  }

  /// `newPlacesAreSavedQuietly(_:)` fails if a project forgets where its videos have been moved to,
  /// or if the user is bothered with it.
  ///
  /// macOS cannot save a locked project. It would ask what to do about that, although the user has
  /// not changed anything.
  ///
  /// - Parameter isLocked: `Bool`. Whether the project was locked in the Finder.
  /// - Throws: Errors from the Mac if a file cannot be written, or if saving would show a message.
  @Test(arguments: [false, true]) func newPlacesAreSavedQuietly(_ isLocked: Bool) async throws {
    let project = try await projects.make(with: ["a.mp4"])
    var place = try await projects.save(project)
    project.close()
    try FileManager.default.moveItem(
      at: projects.folder.appending(path: "a.mp4"), to: projects.folder.appending(path: "Lunch.mp4")
    )
    var details = URLResourceValues()
    details.isUserImmutable = isLocked
    try place.setResourceValues(details)
    let reopened = try await projects.open(place)
    await projects.finish(reopened)
    #expect(projects.names(in: reopened) == ["Lunch"])
    #expect(reopened.hasUnautosavedChanges && reopened.undoManager?.canUndo == false)
    try await reopened.autosave(withImplicitCancellability: false)
    #expect(try projects.saved(at: place).clips.map(\.name) == [isLocked ? "a" : "Lunch"])
    details.isUserImmutable = false
    try place.setResourceValues(details)
  }

  /// `videosComeBackByThemselves()` fails if the user must do more than connecting a disk, or
  /// putting a file back and returning to the app.
  @Test func videosComeBackByThemselves() async throws {
    let names = ["a.mp4", "b.mp4"]
    let project = try await loseVideos(names)
    let application = NSApplication.shared
    let events: [() -> Void] = [
      {
        application.delegate?.applicationDidBecomeActive?(
          Notification(name: NSApplication.didBecomeActiveNotification))
      },
      {
        NSWorkspace.shared.notificationCenter.post(
          NSWorkspace.DidMountVolumeMessage(localizedVolumeName: "Card", volumeURL: backup),
          subject: NSWorkspace.shared)
      },
    ]
    for (name, event) in zip(names, events) {
      try FileManager.default.copyItem(
        at: backup.appending(path: name), to: projects.folder.appending(path: name))
      event()
      await projects.finish(project)
      #expect(projects.names(in: project).last.map { $0 + ".mp4" } == name)
    }
    #expect(projects.names(in: project) == ["a", "b"])
  }

  /// `aRemovedDiskIsNoticed()` fails if the list still offers a video whose disk was pulled out.
  ///
  /// Here, only the end of its file is gone. The other video must stay as it is.
  @Test func aRemovedDiskIsNoticed() async throws {
    let project = try await projects.make(with: ["a.mp4", "b.mp4"])
    let media = project.workspace.media
    let files = project.workspace.project.snapshot.clips.flatMap(\.files)
    let opening = media.opening(of: files[0])
    let video = try FileHandle(forWritingTo: projects.folder.appending(path: "b.mp4"))
    try video.truncate(atOffset: try video.seekToEnd() - 1)
    try video.close()
    NSWorkspace.shared.notificationCenter.post(
      NSWorkspace.DidUnmountVolumeMessage(localizedVolumeName: "Card", volumeURL: backup),
      subject: NSWorkspace.shared)
    while media.missingFiles.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
    #expect(media.missingFiles == [files[1]])
    #expect(opening != nil && media.opening(of: files[0]) == opening)
  }

  /// `ejectingLetsGoOfAllVideos()` fails if a project in the background holds on to a disk that the
  /// user ejects, or if the videos stay closed although the disk is still there.
  ///
  /// The disk of the user stays where it is: only the app is told that it will be ejected.
  @Test func ejectingLetsGoOfAllVideos() async throws {
    let application = NSApplication.shared
    let delegate = try #require(application.delegate as? AppDelegate)
    let open = [
      try await projects.make(with: ["a.mp4"]), try await projects.make(with: ["b.mp4", "c.mp4"]),
    ]
    delegate.letGo(of: try #require(Disk(of: projects.folder)))
    #expect(open.map(\.workspace.media.missingFiles.count) == [1, 2])
    #expect(open.allSatisfy { $0.workspace.preview.visible == nil })
    delegate.applicationDidBecomeActive(
      Notification(name: NSApplication.didBecomeActiveNotification))
    for project in open { await projects.finish(project) }
    #expect(open.map(\.workspace.media.missingFiles.count) == [0, 0])
  }

  /// `missing(in:)` describes a recording whose video does not exist.
  ///
  /// - Parameter folder: `String`. The folder of the video. It must exist, or the panel cannot show
  ///   it.
  /// - Returns: `ProjectClip`. The video is called "missing.mp4".
  private func missing(in folder: String = "/Applications/") -> ProjectClip {
    ProjectClip(
      MediaReference(
        URL(filePath: folder + "missing.mp4"), bookmark: nil,
        identity: MovieIdentity(size: 1, fingerprint: Data())))
  }

  /// `panel(of:after:)` waits until a project lets the user choose files.
  ///
  /// - Parameters:
  ///   - project: `ProjectDocument`. The project.
  ///   - action: `() throws -> Void`. What the user does. Repeated until the panel is there.
  /// - Returns: `NSOpenPanel`. The panel. It is closed already.
  /// - Throws: `ExpectationFailedError` if something else was opened.
  private func panel(
    of project: ProjectDocument, after action: () throws -> Void
  ) async throws -> NSOpenPanel {
    let window = try #require(project.windowForSheet)
    while window.attachedSheet == nil {
      try action()
      try await Task.sleep(for: .milliseconds(20))
    }
    let panel = try #require(window.attachedSheet as? NSOpenPanel)
    panel.cancel(nil)
    while project.workspace.isChoosingVideos { try await Task.sleep(for: .milliseconds(20)) }
    return panel
  }

  /// `theUserCanShowWhereVideosAre()` fails if the command in the menu does not open a panel, if
  /// the panel does not say which video is missing, or if it does not begin where the video was.
  ///
  /// The command must be dimmed as long as nothing is missing. There are two folders, because every
  /// panel remembers the last one.
  @Test func theUserCanShowWhereVideosAre() async throws {
    let project = try projects.openNew()
    let command = try #require(
      NSApplication.shared.mainMenu?.items.lazy.compactMap(\.submenu).flatMap(\.items)
        .first { $0.action == #selector(ProjectDocument.locateVideos(_:)) })
    #expect(!project.validateUserInterfaceItem(command))
    for folder in ["/Applications/", "/Library/"] {
      project.workspace.project.change("Add") { $0.clips = [missing(in: folder)] }
      project.workspace.media.open()
      await projects.finish(project)
      #expect(project.validateUserInterfaceItem(command))
      let panel = try await panel(of: project) { project.locateVideos(nil) }
      #expect(!panel.allowsMultipleSelection && panel.canChooseDirectories && panel.canChooseFiles)
      #expect(panel.message?.contains("missing.mp4") == true && panel.prompt != "Add")
      #expect(panel.directoryURL?.path() == folder)
    }
  }

  /// `everyRowOffersHelp()` fails if the button beside a closed video does nothing, or not what the
  /// user needs.
  @Test func everyRowOffersHelp() async throws {
    let clips = try await projects.make(with: ["a.mp4"]).workspace.project.snapshot.clips
    let project = try projects.openNew()
    let click = TestClick(in: try #require(project.windowForSheet))
    project.workspace.project.change("Add") { $0.clips = clips + [missing()] }
    project.workspace.media.open()
    project.workspace.media.cancel()
    while projects.names(in: project) != ["a"] {
      try click.button(inRow: 0)
      try await Task.sleep(for: .milliseconds(20))
    }
    await projects.finish(project)
    let panel = try await panel(of: project) { try click.button(inRow: 1) }
    #expect(panel.message?.contains("missing.mp4") == true)
  }
}
