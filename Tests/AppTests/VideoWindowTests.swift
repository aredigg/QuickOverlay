// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import MediaPipeline
import OverlayModel
import Testing

@testable import OverlayInterface
@testable import QuickOverlay

/// `VideoWindowTests` guards that the window of the video opens and closes as the user expects.
@Suite(.serialized, .timeLimit(.minutes(1))) @MainActor struct VideoWindowTests {
  /// `projects` opens and closes the projects of a test.
  ///
  /// `TestProjects`. Each test has its own.
  private let projects = TestProjects()

  /// `title(of:in:)` is what the menu says about a command.
  ///
  /// - Parameters:
  ///   - action: `Selector`. The command.
  ///   - project: `ProjectDocument`. The project.
  /// - Returns: `String?`. `nil` if the command is dimmed.
  private func title(of action: Selector, in project: ProjectDocument) -> String? {
    let item = NSMenuItem()
    item.action = action
    return project.validateUserInterfaceItem(item) ? item.title : nil
  }

  /// `theVideoCanHaveItsOwnWindow()` fails if the command does not open and close the window, if
  /// the video is drawn for a window that is gone, or if macOS would ask its questions there.
  ///
  /// - Throws: `any Error`. If there is no video.
  @Test func theVideoCanHaveItsOwnWindow() async throws {
    let action = #selector(ProjectDocument.showVideoWindow(_:))
    #expect(title(of: action, in: try projects.openNew()) == nil)
    let project = try await projects.make(with: ["a.mp4"])
    let main = try #require(project.windowForSheet)
    let preview = project.workspace.preview
    for close in [{ project.showVideoWindow(nil) }, { project.videoWindow?.window?.close() }] {
      #expect(title(of: action, in: project) == "Open Video Window")
      project.showVideoWindow(nil)
      let window = try #require(project.videoWindow?.window)
      #expect(window.isVisible && preview.isSeenTwice && project.windowForSheet === main)
      #expect(window.title.hasSuffix("– Video"))
      #expect(title(of: action, in: project) == "Close Video Window")
      close()
      #expect(project.videoWindow == nil && !window.isVisible && !preview.isSeenTwice)
    }
    #expect(projects.all.contains(project))
  }

  /// `theVideoWindowGoesWithItsProject()` fails if only the video stays when the user closes the
  /// window of the project.
  ///
  /// - Throws: `any Error`. If there is no video.
  @Test func theVideoWindowGoesWithItsProject() async throws {
    let project = try await projects.make(with: ["a.mp4"])
    project.showVideoWindow(nil)
    let window = try #require(project.videoWindow?.window)
    project.updateChangeCount(.changeCleared)
    project.windowForSheet?.performClose(nil)
    while projects.all.contains(project) { try await Task.sleep(for: .milliseconds(10)) }
    #expect(!window.isVisible)
  }

  /// `theFullScreenEndsWhereItBegan(isOpen:)` fails if Esc or the command does not end the full
  /// screen, or if a window stays that the user did not open.
  ///
  /// The display is never really filled, because the user may be working.
  ///
  /// - Parameter isOpen: `Bool`. Whether the video had a window before.
  /// - Throws: `any Error`. If there is no video.
  @Test(arguments: [false, true]) func theFullScreenEndsWhereItBegan(isOpen: Bool) async throws {
    let action = #selector(ProjectDocument.showVideoInFullScreen(_:))
    let project = try await projects.make(with: ["a.mp4"])
    for leave: () throws -> Void in [
      { project.showVideoInFullScreen(nil) },
      {
        guard let window = project.videoWindow?.window else { return }
        window.sendEvent(try TestClick(in: window).event(for: .escape, isHeld: false))
      },
    ] {
      let video = VideoWindow(for: project.workspace, beside: project.windowForSheet)
      project.addWindowController(video)
      let notification = Notification(name: NSWindow.didExitFullScreenNotification)
      var switches = 0
      video.switchFullScreen = {
        switches += 1
        if video.isFull {
          video.windowDidExitFullScreen(notification)
        } else {
          video.windowWillEnterFullScreen(notification)
        }
      }
      if isOpen { video.open(isFull: false) }
      #expect(title(of: action, in: project) == "Show Video in Full Screen")
      project.showVideoInFullScreen(nil)
      #expect(video.isFull && title(of: action, in: project) == "Leave Full Screen Video")
      try leave()
      #expect(!video.isFull && switches == 2 && (project.videoWindow === video) == isOpen)
      video.close()
    }
  }

  /// `theItemsCanBeSeenAlone()` fails if the command does not hide and show the video, or if it
  /// says the wrong thing.
  ///
  /// - Throws: `any Error`. If there is no video.
  @Test func theItemsCanBeSeenAlone() async throws {
    let action = #selector(ProjectDocument.hideVideo(_:))
    #expect(title(of: action, in: try projects.openNew()) == nil)
    let project = try await projects.make(with: ["a.mp4"])
    for (name, isHidden) in [("Show Only the Items", true), ("Show the Video Again", false)] {
      #expect(title(of: action, in: project) == name)
      project.hideVideo(nil)
      #expect(project.workspace.preview.isVideoHidden == isHidden)
    }
  }

  /// `aSecondDisplayIsUsed()` fails if the window of the video covers the project although there is
  /// another display, or if it does not fit on its display.
  @Test func aSecondDisplayIsUsed() {
    let home = NSRect(x: 0, y: 0, width: 2560, height: 1050)
    let other = NSRect(x: -1080, y: 200, width: 1080, height: 1900)
    #expect(other.contains(VideoWindow.frame(among: [home, other], home: home)))
    #expect(home.contains(VideoWindow.frame(among: [home], home: home)))
    #expect(home.contains(VideoWindow.frame(among: [home, other], home: other)))
  }
}
