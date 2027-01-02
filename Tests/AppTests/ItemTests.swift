// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import MediaPipeline
import OverlayModel
import Testing

@testable import OverlayInterface
@testable import QuickOverlay

/// `ItemTests` guards that the user can put items on the video.
///
/// The tests run inside the finished app, because only macOS can drag something.
@Suite(.serialized, .timeLimit(.minutes(1))) @MainActor struct ItemTests {
  /// `projects` opens and closes the projects of a test.
  ///
  /// `TestProjects`. Each test has its own.
  private let projects = TestProjects()

  /// `picture(of:in:)` finds the picture of the video in the window.
  ///
  /// - Parameters:
  ///   - layer: `CALayer`. What the video is drawn on.
  ///   - view: `NSView?`. Where to look.
  /// - Returns: `CGRect?`. From the bottom left corner of the window. `nil` if it is not there.
  private func picture(of layer: CALayer, in view: NSView?) -> CGRect? {
    guard let view else { return nil }
    if view.layer === layer { return view.convert(view.bounds, to: nil) }
    return view.subviews.lazy.compactMap { picture(of: layer, in: $0) }.first
  }

  /// `choices(in:)` looks for rows of buttons of which one is always chosen.
  ///
  /// - Parameter view: `NSView`. Where to look.
  /// - Returns: `[NSSegmentedControl]`. All of them.
  private func choices(in view: NSView) -> [NSSegmentedControl] {
    let own = (view as? NSSegmentedControl).map { [$0] } ?? []
    return own + view.subviews.flatMap(choices)
  }

  /// `draggingIsNotTheOnlyWay()` fails if an item of the library cannot be added with a
  /// double-click, with Return or with the button in its row.
  ///
  /// The fourth row is the speed as a number. The window is not at the front, so macOS only takes
  /// a click for it if Command is held.
  @Test func draggingIsNotTheOnlyWay() async throws {
    let project = try await projects.make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let content = project.workspace.project
    let library = try #require(window.lists.last)
    let row = library.convert(library.rect(ofRow: 3), to: nil)
    let mouse = TestClick(in: window)
    let middle = CGPoint(x: row.minX + 180, y: row.midY)
    try mouse.click(middle, holding: .command)
    try await projects.wait(in: window) { library.selectedRow == 3 }
    window.makeFirstResponder(library)
    try mouse.press(.enter)
    try await projects.wait(in: window) { content.snapshot.items.count == 2 }
    try mouse.click(middle, times: 2)
    try await projects.wait(in: window) { content.snapshot.items.count == 3 }
    try mouse.click(CGPoint(x: row.maxX - 24, y: row.midY))
    try await projects.wait(in: window) { content.snapshot.items.count == 4 }
    #expect(content.snapshot.items.dropFirst().allSatisfy { $0.style == .digits })
  }

  /// `theMouseMovesAnItem()` fails if an item on the video does not follow the mouse, if it is not
  /// pulled to the middle of the picture, or if Command does not keep it from being pulled.
  @Test func theMouseMovesAnItem() async throws {
    let stored = StoredChoices(named: ["placementMode"])
    defer { stored.restore() }
    let project = try await projects.make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let (preview, content) = (project.workspace.preview, project.workspace.project)
    try await projects.wait(in: window) { preview.visible != nil }
    let (screen, editor) = (try #require(preview.visible?.screen), project.workspace.editor)
    editor.mode = .free
    let frame = try #require(picture(of: screen.layer, in: window.contentView))
    let (unit, mouse) = (frame.width / 1920, TestClick(in: window))
    func place(_ x: Double, _ y: Double) -> CGPoint {
      CGPoint(x: frame.minX + x * unit, y: frame.maxY - y * unit)
    }
    func dial() -> SIMD2<Double> {
      content.snapshot.items.first?.place.point(in: [1920, 1080]) ?? .zero
    }
    #expect(dial() == [216, 864])
    for isFree in [false, true] {
      try mouse.hold(isFree ? .command : [])
      try mouse.drag(from: place(dial().x, 864), to: place(500, 500))
      try await projects.wait(in: window) { dial().y < 600 }
      try mouse.drag(from: place(dial().x, dial().y), to: place(967, 864))
      try await projects.wait(in: window) { dial().y > 800 }
      #expect(abs(dial().x - (isFree ? 967 : 960)) < (isFree ? 3 : 0.001))
      #expect(editor.selected.map(\.style) == [.dial])
    }
    try mouse.hold([])
  }

  /// `theGridIsChosenInTheToolbar()` fails if the user cannot choose the grid in the
  /// toolbar or in the menu, if the menu ticks another way, if
  /// an item that is dragged or added then is between two cells, or if it gets there without being
  /// moved.
  @Test func theGridIsChosenInTheToolbar() async throws {
    let stored = StoredChoices(named: ["placementMode"])
    defer { stored.restore() }
    let project = try await projects.make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let (preview, content) = (project.workspace.preview, project.workspace.project)
    let editor = project.workspace.editor
    editor.mode = .free
    try await projects.wait(in: window) { preview.visible != nil }
    let screen = try #require(preview.visible?.screen)
    let frame = try #require(picture(of: screen.layer, in: window.contentView))
    let (unit, mouse) = (frame.width / 1920, TestClick(in: window))
    func place(_ x: Double, _ y: Double) -> CGPoint {
      CGPoint(x: frame.minX + x * unit, y: frame.maxY - y * unit)
    }
    let pickers = window.toolbar?.items.compactMap(\.view).flatMap(choices) ?? []
    let picker = try #require(pickers.first { $0.segmentCount == PlacementMode.allCases.count })
    picker.selectedSegment = 1
    #expect(picker.sendAction(picker.action, to: picker.target))
    try await projects.wait(in: window) { editor.mode == .grid }
    #expect(content.snapshot.items.map(\.mode) == [.free])
    let commands = NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items) ?? []
    let action = #selector(ProjectDocument.changePlacement(_:))
    let modes = commands.filter { $0.action == action }
    #expect(modes.count == PlacementMode.allCases.count)
    for mode in modes.reversed() + [modes[1]] {
      #expect(NSApp.sendAction(action, to: project, from: mode))
      #expect(modes.filter { project.validateUserInterfaceItem($0) && $0.state == .on } == [mode])
    }
    #expect(editor.mode == .grid && content.snapshot.items.map(\.mode) == [.free])
    try mouse.drag(from: place(216, 864), to: place(700, 400))
    try await projects.wait(in: window) { content.snapshot.items.map(\.mode) == [.grid] }
    project.workspace.add(ItemTemplate(.height, as: .digits))
    let layout = content.layout(in: [1920, 1080])
    #expect(content.items.map(\.mode) == [.grid, .grid])
    for item in content.items {
      #expect(layout.frame(of: item).middle == item.place.point(in: [1920, 1080]))
      #expect((layout.frame(of: item).low / 120).rounded(.down) * 120 == layout.frame(of: item).low)
    }
  }

  /// `heldKeysAddToTheSelection()` fails if a click with Shift or Command selects nothing more, or
  /// if one without them leaves something else selected.
  ///
  /// - Throws: `any Error`. If the video does not appear.
  @Test func heldKeysAddToTheSelection() async throws {
    let project = try await projects.make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let editor = project.workspace.editor
    let screen = try #require(project.workspace.preview.visible?.screen)
    let frame = try #require(picture(of: screen.layer, in: window.contentView))
    let (unit, mouse) = (frame.width / 1920, TestClick(in: window))
    let dial = CGPoint(x: frame.minX + 216 * unit, y: frame.maxY - 864 * unit)
    for keys in [NSEvent.ModifierFlags.shift, .command] {
      project.workspace.add(ItemTemplate(.height, as: .digits))
      try mouse.click(dial)
      try await projects.wait(in: window) { editor.selected.map(\.style) == [.dial] }
      project.workspace.add(ItemTemplate(.height, as: .digits))
      try mouse.click(dial, holding: keys)
      try await projects.wait(in: window) { editor.selected.map(\.style) == [.dial, .digits] }
    }
  }

  /// `theKeysAreForTheItems()` fails if the keys and the commands in the Edit menu do not work with
  /// the items after a click on the video, or if they remove the recording instead.
  @Test func theKeysAreForTheItems() async throws {
    let project = try await projects.make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let (preview, content) = (project.workspace.preview, project.workspace.project)
    let editor = project.workspace.editor
    try await projects.wait(in: window) { preview.visible != nil }
    let screen = try #require(preview.visible?.screen)
    let frame = try #require(picture(of: screen.layer, in: window.contentView))
    let (unit, mouse) = (frame.width / 1920, TestClick(in: window))
    project.workspace.add(ItemTemplate(.height, as: .digits))
    project.workspace.selection = Set(content.snapshot.clips.map(\.id))
    let dial = CGPoint(x: frame.minX + 216 * unit, y: frame.maxY - 864 * unit)
    try mouse.click(dial)
    try await projects.wait(in: window) {
      editor.selected.map(\.style) == [.dial] && project.workspace.areArrowsForItems
    }
    func perform(_ action: Selector) -> Bool {
      window.firstResponder?.tryToPerform(action, with: nil) == true
    }
    #expect(perform(#selector(NSText.selectAll(_:))) && editor.selected.count == 2)
    try mouse.press(.escape)
    try await projects.wait(in: window) { editor.selected.isEmpty }
    try mouse.click(dial)
    try await projects.wait(in: window) {
      editor.selected.count == 1 && project.workspace.areArrowsForItems
    }
    try mouse.press(.delete)
    try await projects.wait(in: window) { content.snapshot.items.map(\.style) == [.digits] }
    #expect(content.snapshot.clips.count == 1)
    #expect(project.undoManager?.undoMenuItemTitle == "Undo Remove Speed Dial")
    let commands = NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items) ?? []
    let duplicate = try #require(
      commands.first { $0.representedObject as? ItemCommand == .duplicate })
    #expect(!project.validateUserInterfaceItem(duplicate))
    #expect(perform(#selector(NSText.selectAll(_:))))
    #expect(project.validateUserInterfaceItem(duplicate))
    #expect(NSApp.sendAction(try #require(duplicate.action), to: project, from: duplicate))
    #expect(content.snapshot.items.count == 2)
  }

  /// `arrowsMoveTheSelectedItem()` fails if an arrow key shows another picture of the video instead
  /// of moving the selected item, if holding it down is more than one change, or if the arrow keys
  /// do not go back to the video afterwards.
  ///
  /// The app is not in front during tests, so the menu is told which project is meant.
  @Test func arrowsMoveTheSelectedItem() async throws {
    let project = try await projects.make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let (preview, content) = (project.workspace.preview, project.workspace.project)
    let playback = project.workspace.playback
    try await projects.wait(in: window) { preview.visible != nil }
    let screen = try #require(preview.visible?.screen)
    let frame = try #require(picture(of: screen.layer, in: window.contentView))
    let (unit, mouse) = (frame.width / 1920, TestClick(in: window))
    func dial() -> SIMD2<Double>? { content.snapshot.items.first?.place.point(in: [1920, 1080]) }
    let start = playback.time
    let menus = NSApp.mainMenu?.items.compactMap { $0.submenu as? PlaybackMenu }
    let command = try #require(
      menus?.first?.items.first { $0.action == #selector(ProjectDocument.showNextFrame(_:)) })
    command.target = project
    defer { command.target = nil }
    try mouse.click(CGPoint(x: frame.minX + 216 * unit, y: frame.maxY - 864 * unit))
    try await projects.wait(in: window) { project.workspace.areArrowsForItems }
    for isHeld in [false, true, true] { try mouse.press(.right, isHeld: isHeld) }
    #expect(dial() == [216, 864])
    try mouse.release(.right)
    try await projects.wait(in: window) { dial() == [219, 864] }
    try mouse.press(.up)
    try mouse.release(.up)
    try await projects.wait(in: window) { dial() == [219, 863] }
    #expect(playback.time == start)
    try mouse.press(.escape)
    try await projects.wait(in: window) { !project.workspace.areArrowsForItems }
    try mouse.press(.right)
    try await projects.wait(in: window) { playback.time != start }
    #expect(dial() == [219, 863])
  }

  /// `theSettingsFollowTheSelection()` fails if the settings of a selected item are not in the
  /// panel, if they stay when nothing is selected, or if a switch there changes nothing.
  @Test func theSettingsFollowTheSelection() async throws {
    let stored = StoredChoices(named: ["isInformationShown", "isItemFieldOpen"])
    defer { stored.restore() }
    UserDefaults.standard.set(true, forKey: "isItemFieldOpen")
    let project = try await projects.make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let (editor, content) = (project.workspace.editor, project.workspace.project)
    project.workspace.isInformationShown = true
    func switches(in view: NSView) -> [NSSwitch] {
      ((view as? NSSwitch).map { [$0] } ?? []) + view.subviews.flatMap(switches)
    }
    func all() -> [NSSwitch] { window.contentView.map(switches) ?? [] }
    try await projects.wait(in: window) { all().isEmpty }
    editor.selection = Set(content.items.map(\.id))
    try await projects.wait(in: window) { all().count == 2 }
    try #require(all().first).performClick(nil)
    try await projects.wait(in: window) { content.snapshot.items.first?.settings.title == "" }
    editor.selection = []
    try await projects.wait(in: window) { all().isEmpty }
  }

  /// `aDroppedItemIsUnderTheMouse()` fails if nothing happens when the user drops an item of the
  /// library on the video, if it is somewhere else than the mouse, or if the change has no name
  /// that helps the user to undo it.
  ///
  /// The first rows are the titles of the library and of the speed, and the speed dial.
  @Test func aDroppedItemIsUnderTheMouse() async throws {
    let stored = StoredChoices(named: ["placementMode"])
    defer { stored.restore() }
    let project = try await projects.make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let preview = project.workspace.preview
    project.workspace.editor.mode = .free
    try await projects.wait(in: window) { preview.visible != nil }
    let screen = try #require(preview.visible?.screen)
    let frame = try #require(picture(of: screen.layer, in: window.contentView))
    let place = CGPoint(x: frame.minX + frame.width / 4, y: frame.maxY - frame.height / 4)
    let drag = try TestDrag(libraryRow: 3, to: place, in: window)
    #expect(drag.drop())
    let content = project.workspace.project
    try await projects.wait(in: window) { content.snapshot.items.count == 2 }
    let item = try #require(content.snapshot.items.last)
    let found = item.place.point(in: [1920, 1080])
    #expect(item.measure == .speed && item.style == .digits)
    #expect(abs(found.x - 480) < 4 && abs(found.y - 270) < 4)
    #expect(project.undoManager?.undoMenuItemTitle == "Undo Add Speed Digits")
    project.undoManager?.undo()
    #expect(content.snapshot.items.map(\.style) == [.dial])
  }
}
