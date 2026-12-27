// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import MediaPipeline
import OverlayModel
import Testing

@testable import OverlayInterface
@testable import QuickOverlay

/// `PlayingTests` guards that videos can be played with the keyboard, the menu bar and the mouse.
///
/// The tests run inside the finished app.
@Suite(.timeLimit(.minutes(1))) @MainActor struct PlayingTests {
  /// `KeyListener` is something in a window that needs keys, but is no text.
  ///
  /// ## Purpose
  ///
  /// Shows that keys really arrive where the user looks.
  private final class KeyListener: NSView {
    /// `heard` are the keys that have come.
    ///
    /// `[UInt16]`. As in ``TestKey``.
    private(set) var heard: [UInt16] = []

    /// `acceptsFirstResponder` tells macOS that this wants the keyboard.
    ///
    /// `Bool`. Always `true`.
    override var acceptsFirstResponder: Bool { true }

    /// `keyDown(with:)` remembers a key.
    ///
    /// - Parameter event: `NSEvent`. The key.
    override func keyDown(with event: NSEvent) { heard.append(event.keyCode) }
  }

  /// `projects` opens and closes the projects of a test.
  ///
  /// `TestProjects`. Each test has its own.
  private let projects = TestProjects()

  /// `menu` has the commands for playing.
  ///
  /// `PlaybackMenu?`. In the menu bar of the app.
  private var menu: PlaybackMenu? {
    NSApplication.shared.mainMenu?.items.lazy.compactMap { $0.submenu as? PlaybackMenu }.first
  }

  /// `items` are the commands of the menu, and of the menu inside it.
  ///
  /// `[NSMenuItem]`. From top to bottom.
  private var items: [NSMenuItem] {
    (menu?.items ?? []).flatMap { $0.submenu?.items ?? [$0] }.filter { !$0.isSeparatorItem }
  }

  /// `make(with:)` creates a project that gets the commands of the menu.
  ///
  /// The app is not in front during tests. So macOS does not know which project is meant.
  ///
  /// - Parameter names: `[String]`. The names of its videos.
  /// - Returns: `(ProjectDocument, Playback)`. The project, and what plays its videos.
  /// - Throws: Errors from AVFoundation if a video cannot be created.
  private func make(with names: [String]) async throws -> (ProjectDocument, Playback) {
    let project = try await projects.make(with: names)
    for item in items { item.target = project }
    while !project.workspace.playback.isPossible { try await Task.sleep(for: .milliseconds(20)) }
    return (project, project.workspace.playback)
  }

  /// `theKeysReachTheVideo()` fails if a key does something else than expected, or if it selects
  /// another video whose name begins with this letter.
  ///
  /// In a normal list, only the first letter after a pause does that. So a letter comes first.
  @Test func theKeysReachTheVideo() async throws {
    let (project, playback) = try await make(with: ["jump.mp4", "kite.mp4", "land.mp4"])
    let window = try await projects.watch(project)
    let click = TestClick(in: window)
    let video = try #require(project.workspace.preview.visible)
    let speeds: [(TestKey, Double)] = [
      (.l, 1), (.l, 2), (.j, -1), (.k, 0), (.k, 0), (.space, 1), (.space, 0),
    ]
    for (number, (key, speed)) in speeds.enumerated() {
      try click.press(key)
      #expect(playback.speed == speed, "\(number)")
    }
    let steps: [(TestKey, Int)] = [(.home, 0), (.right, 1), (.end, 9), (.left, 8), (.home, 0)]
    for (key, picture) in steps {
      try click.press(key)
      try await projects.wait(in: window) { video.screen.number == picture }
    }
    try click.press(.space)
    try await projects.wait(in: window) { video.screen.number != 0 }
    #expect(project.workspace.preview.visible?.screen === video.screen)
  }

  /// `theListFollowsTheVideo()` fails if the next video is not played when one has ended, or if the
  /// list shows another one as selected than the one that is seen.
  ///
  /// The user must also find it if there are more videos in the list than fit into the window.
  @Test func theListFollowsTheVideo() async throws {
    let names = (10..<30).map { "\($0)" }
    let (project, playback) = try await make(with: names.map { $0 + ".mp4" })
    let window = try await projects.watch(project)
    let (workspace, list) = (project.workspace, try #require(window.list))
    let row = list.rows(in: list.visibleRect).upperBound - 1
    try #require(row + 1 < names.count)
    workspace.selection = [workspace.project.snapshot.clips[row].id]
    try await projects.wait(in: window) { workspace.preview.visible?.name == names[row] }
    playback.changeSpeed(to: 2)
    try TestClick(in: window).press(.space)
    try await projects.wait(in: window) { workspace.preview.visible?.name == names[row + 1] }
    #expect(playback.speed == 2)
    try await projects.wait(in: window) {
      list.selectedRowIndexes == [row + 1] && list.visibleRect.contains(list.rect(ofRow: row + 1))
    }
  }

  /// `theButtonsReachTheVideo()` fails if a button below the video does something else than it
  /// shows.
  @Test func theButtonsReachTheVideo() async throws {
    let (project, playback) = try await make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let video = try #require(project.workspace.preview.visible)
    let buttons = window.playbackButtons
    try #require(buttons.count == 4)
    for (button, picture) in [(2, 1), (2, 2), (0, 1)] {
      buttons[button].performClick(nil)
      #expect(video.player.target == picture)
    }
    for speed in [1.0, 0] {
      buttons[1].performClick(nil)
      #expect(playback.speed == speed)
    }
  }

  /// `theSliderReachesTheVideo()` fails if the video does not follow the mouse, if it is played
  /// while the user holds the slider, or if it does not go on afterwards.
  @Test func theSliderReachesTheVideo() async throws {
    let (project, playback) = try await make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let video = try #require(project.workspace.preview.visible)
    let click = TestClick(in: window)
    playback.changeSpeed(to: 0.25)
    try click.press(.space)
    try click.drag(from: 0.4, to: 0.7)
    while video.player.target < 5 { try await Task.sleep(for: .milliseconds(20)) }
    #expect(playback.speed == 0)
    try click.release(at: 0.7)
    while playback.speed != 0.25 { try await Task.sleep(for: .milliseconds(20)) }
  }

  /// `aHeldKeyNeverHoldsUpTheApp()` fails if the app stands still while the user holds an arrow
  /// key, or if another held key does its command again and again.
  ///
  /// macOS would let the app wait for at least 0.4 s here. If the command key is held down too,
  /// this is not the business of this menu.
  @Test func aHeldKeyNeverHoldsUpTheApp() async throws {
    let (project, playback) = try await make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let click = TestClick(in: window)
    let video = try #require(project.workspace.preview.visible)
    let other = try click.event(for: .commandRight, isHeld: true)
    #expect(menu?.performKeyEquivalent(with: other) == false && video.player.target == 0)
    try click.press(.right)
    let time = try ContinuousClock().measure {
      for _ in 0..<8 { try click.press(.right, isHeld: true) }
    }
    #expect(time < .seconds(0.2))
    try await projects.wait(in: window) { video.screen.number == 9 }
    for key in [TestKey.l, .space] {
      try click.press(key)
      let speed = playback.speed
      try click.press(key, isHeld: true)
      #expect(playback.speed == speed)
    }
  }

  /// `aTextKeepsItsKeys()` fails if somebody who writes a text in the window plays the video.
  @Test func aTextKeepsItsKeys() async throws {
    let (project, playback) = try await make(with: ["a.mp4"])
    let window = try #require(project.windowForSheet)
    let text = NSTextView()
    text.string = "abc"
    window.contentView?.addSubview(text)
    #expect(window.makeFirstResponder(text))
    text.setSelectedRange(NSRange(location: 2, length: 0))
    let click = TestClick(in: window)
    try click.press(.left)
    try click.press(.left, isHeld: true)
    #expect(text.selectedRange().location == 0)
    for key in [TestKey.space, .j, .k, .l] { try click.press(key) }
    #expect(text.string == " jklabc" && playback.speed == 0)
  }

  /// `theTitleKeepsItsKeys()` fails if somebody who renames a project plays the video.
  ///
  /// macOS shows the name in a part of the window that belongs to another program.
  @Test func theTitleKeepsItsKeys() async throws {
    let (project, playback) = try await make(with: ["a.mp4"])
    _ = try await projects.save(project)
    let window = try #require(project.windowForSheet)
    let content = try #require(window.contentView)
    project.rename(nil)
    while (window.firstResponder as? NSView)?.isDescendant(of: content) ?? true {
      try await Task.sleep(for: .milliseconds(20))
    }
    try TestClick(in: window).press(.l)
    #expect(playback.speed == 0)
  }

  /// `otherWindowsKeepTheirKeys()` fails if keys play the video although they are pressed in
  /// another window, such as the one that opens projects.
  @Test func otherWindowsKeepTheirKeys() async throws {
    let (_, playback) = try await make(with: ["a.mp4"])
    let window = NSWindow(
      contentRect: .zero, styleMask: .titled, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let listener = KeyListener()
    window.contentView = listener
    #expect(window.makeFirstResponder(listener))
    window.alphaValue = 0
    window.orderBack(nil)
    window.makeKey()
    defer { window.close() }
    for key in [TestKey.space, .l, .right] { try TestClick(in: window).press(key) }
    #expect(listener.heard == [TestKey.space, .l, .right].map(\.code) && playback.speed == 0)
  }

  /// `theMenuFollowsTheVideo()` fails if a command can be chosen although there is nothing to
  /// play, or if the menu tells something else than what happens.
  ///
  /// It must also be right after a project was closed while its video was played. As long as there
  /// is nothing to play, a key does nothing, however long it is held.
  @Test func theMenuFollowsTheVideo() async throws {
    let empty = try projects.openNew()
    #expect(items.count { empty.validateUserInterfaceItem($0) } == 0)
    let click = TestClick(in: try #require(empty.windowForSheet))
    for isHeld in [false, true] {
      let key = try click.event(for: .right, isHeld: isHeld)
      #expect(menu?.performKeyEquivalent(with: key) == true)
    }
    let (project, _) = try await make(with: ["a.mp4"])
    let speeds = items.filter { $0.action == #selector(ProjectDocument.changeSpeed(_:)) }
    #expect(speeds.count == Playback.speeds.count)
    let play = try #require(items.first)
    for (command, title, speed) in [(play, "Pause", 2), (play, "Play", 2)]
      + [(speeds[0], "Play", 0), (play, "Pause", 0)]
    {
      let action = try #require(command.action)
      #expect(NSApplication.shared.sendAction(action, to: project, from: command))
      #expect(items.count { project.validateUserInterfaceItem($0) } == items.count)
      #expect(play.title == title)
      #expect(speeds.map { $0.state == .on } == speeds.indices.map { $0 == speed })
    }
    project.close()
    play.target = nil
    menu?.update()
    #expect(play.title == "Play" && !play.isEnabled)
  }

  /// `nothingIsPlayedBehindAMessage()` fails if a key plays the video while the user has to answer
  /// a question first.
  @Test func nothingIsPlayedBehindAMessage() async throws {
    let (project, _) = try await make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let video = try #require(project.workspace.preview.visible)
    let play = try #require(items.first)
    let sheet = NSWindow()
    window.beginSheet(sheet) { _ in }
    #expect(!project.validateUserInterfaceItem(play))
    let key = try TestClick(in: window).event(for: .right, isHeld: true)
    #expect(menu?.performKeyEquivalent(with: key) == true && video.player.target == 0)
    window.endSheet(sheet)
    while window.attachedSheet != nil { try await Task.sleep(for: .milliseconds(20)) }
    #expect(project.validateUserInterfaceItem(play))
  }
}
