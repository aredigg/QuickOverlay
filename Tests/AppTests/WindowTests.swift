// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import MediaPipeline
import Testing

@testable import OverlayInterface
@testable import QuickOverlay

/// `WindowTests` guards the windows in which projects are shown.
///
/// The tests run inside the finished app. They run one after the other, because all windows share
/// what the user chose last.
@MainActor @Suite(.serialized) struct WindowTests {
  /// `projects` opens and closes the projects of a test.
  ///
  /// `TestProjects`. Each test has its own.
  private let projects = TestProjects()

  /// `becomesTrue(_:)` waits for something that macOS does a moment later.
  ///
  /// - Parameter condition: `() -> Bool`. What is expected.
  /// - Returns: `Bool`. Whether it was fulfilled within five seconds.
  /// - Throws: `CancellationError` if the test is cancelled.
  private func becomesTrue(_ condition: () -> Bool) async throws -> Bool {
    let end = ContinuousClock.now + .seconds(5)
    while !condition() && ContinuousClock.now < end {
      try await Task.sleep(for: .milliseconds(20))
    }
    return condition()
  }

  /// `everyWindowCanBeSeen()` fails if a new window covers another one completely.
  @Test func everyWindowCanBeSeen() throws {
    let frames = try (0..<3).compactMap { _ in try projects.openNew().windowForSheet?.frame }
    #expect(Set(frames.map(\.minX)).count == 3 && Set(frames.map(\.maxY)).count == 3)
  }

  /// `theContentAlwaysFits()` fails if a window can be made so small that something is cut off.
  @Test func theContentAlwaysFits() async throws {
    let window = try #require(projects.openNew().windowForSheet)
    #expect(
      try await becomesTrue {
        window.contentMinSize.width >= 800 && window.contentMinSize.height >= 500
      })
  }

  /// `splitViews(in:)` finds the parts of a window that stand side by side.
  ///
  /// - Parameter view: `NSView?`. Where to look.
  /// - Returns: `[NSSplitViewController]`. The outer one first.
  private func splitViews(in view: NSView?) -> [NSSplitViewController] {
    guard let view else { return [] }
    let own = (view as? NSSplitView)?.delegate as? NSSplitViewController
    return [own].compactMap(\.self) + view.subviews.flatMap(splitViews)
  }

  /// `panel(of:)` finds the panel beside the video.
  ///
  /// - Parameter project: `ProjectDocument`. The project.
  /// - Returns: `NSSplitViewItem?`. `nil` as long as there is none.
  private func panel(of project: ProjectDocument) -> NSSplitViewItem? {
    splitViews(in: project.windowForSheet?.contentView).flatMap(\.splitViewItems)
      .first { $0.behavior == .inspector }
  }

  /// `thePanelCanBeHidden()` fails if the command in the View menu does not hide the panel beside
  /// the video, if it does not come back, if the menu tells something else, or if a new window does
  /// not remember this.
  @Test func thePanelCanBeHidden() async throws {
    let choices = StoredChoices()
    defer { choices.restore() }
    let command = NSMenuItem()
    command.action = #selector(ProjectDocument.showInformation(_:))
    #expect(try !projects.openNew().validateUserInterfaceItem(command))
    let project = try await projects.make(with: ["a.mp4"])
    project.workspace.isInformationShown = true
    for (isHidden, title) in [(true, "Hide Information"), (false, "Show Information")] {
      #expect(project.validateUserInterfaceItem(command) && command.title == title)
      #expect(
        NSApp.sendAction(#selector(ProjectDocument.showInformation(_:)), to: project, from: nil))
      #expect(try await becomesTrue { panel(of: project)?.isCollapsed == isHidden })
      let other = try await projects.make(with: ["\(isHidden).mp4"])
      #expect(try await becomesTrue { (panel(of: other)?.isCollapsed ?? true) == isHidden })
    }
  }

  /// `theGuidesAreRemembered()` fails if the command in the View menu does not show the lines on
  /// the video, if the menu tells something else, or if a new window does not remember this.
  @Test func theGuidesAreRemembered() async throws {
    let choices = StoredChoices()
    defer { choices.restore() }
    let (command, action) = (NSMenuItem(), #selector(ProjectDocument.showGuides(_:)))
    command.action = action
    let project = try await projects.make(with: ["a.mp4"])
    project.workspace.areGuidesShown = false
    for (isShown, title) in [(true, "Show Guides"), (false, "Hide Guides")] {
      #expect(project.validateUserInterfaceItem(command) && command.title == title)
      #expect(NSApp.sendAction(action, to: project, from: nil))
      #expect(try projects.openNew().workspace.areGuidesShown == isShown)
    }
  }

  /// `aSecondPressCounts(pause:)` fails if the panel stays away when the user presses the key
  /// twice.
  ///
  /// - Parameter pause: `Int`. The time between both presses, in milliseconds.
  /// - Throws: `CancellationError` if the test is cancelled, or what opening a project throws.
  @Test(arguments: [0, 60, 200]) func aSecondPressCounts(pause: Int) async throws {
    let choices = StoredChoices()
    defer { choices.restore() }
    let project = try await projects.make(with: ["a.mp4"])
    project.workspace.isInformationShown = true
    #expect(try await becomesTrue { panel(of: project)?.isCollapsed == false })
    project.showInformation(nil)
    try await Task.sleep(for: .milliseconds(pause))
    project.showInformation(nil)
    try await Task.sleep(for: .milliseconds(500))
    #expect(project.workspace.isInformationShown && panel(of: project)?.isCollapsed == false)
  }

  /// `thePartsKeepTheirWidth()` fails if the list or the panel cannot be made wider, or if a new
  /// window does not show them as wide as the last one.
  @Test func thePartsKeepTheirWidth() async throws {
    let choices = StoredChoices()
    defer { choices.restore() }
    let project = try await projects.make(with: ["a.mp4"])
    project.workspace.isInformationShown = true
    #expect(try await becomesTrue { panel(of: project)?.isCollapsed == false })
    let splits = splitViews(in: project.windowForSheet?.contentView).map(\.splitView)
    try #require(splits.count == 2)
    for (list, information) in [(260.0, 350.0), (330.0, 240.0)] {
      splits[0].setPosition(list, ofDividerAt: 0)
      splits[1].setPosition(splits[1].frame.width - information, ofDividerAt: 0)
      let wanted = [list, information]
      #expect(try await becomesTrue { widths(in: project) == wanted })
      let other = try await projects.make(with: ["\(list).mp4"])
      #expect(try await becomesTrue { widths(in: other) == wanted })
    }
  }

  /// `theLineBetweenTheListsStays()` fails if the list of recordings cannot be made higher, if it
  /// can hide the library, or if a new window does not show it as high as the last one.
  @Test func theLineBetweenTheListsStays() async throws {
    let choices = StoredChoices()
    defer { choices.restore() }
    let project = try await projects.make(with: ["a.mp4"])
    let window = try #require(project.windowForSheet)
    func frame(in project: ProjectDocument) -> CGRect? {
      let list = project.windowForSheet?.list?.enclosingScrollView
      return list.map { $0.convert($0.bounds, to: nil) }
    }
    #expect(try await becomesTrue { frame(in: project) != nil })
    for (way, isPossible) in [(70.0, true), (-50, true), (5000, false)] {
      let old = try #require(frame(in: project))
      let place = CGPoint(x: old.midX, y: old.minY)
      try TestClick(in: window).drag(from: place, to: CGPoint(x: old.midX, y: old.minY - way))
      if isPossible {
        #expect(try await becomesTrue { frame(in: project)?.height == old.height + way })
      } else {
        #expect(try await becomesTrue { frame(in: project)?.height != old.height })
        #expect(try #require(frame(in: project)).minY > 90)
      }
      let wanted = try #require(frame(in: project)).height
      let other = try await projects.make(with: ["\(way).mp4"])
      #expect(try await becomesTrue { frame(in: other)?.height == wanted })
    }
  }

  /// `widths(in:)` measures the list and the panel.
  ///
  /// - Parameter project: `ProjectDocument`. The project.
  /// - Returns: `[Double]`. In points, the list first.
  private func widths(in project: ProjectDocument) -> [Double] {
    let items = splitViews(in: project.windowForSheet?.contentView).flatMap(\.splitViewItems)
    return items.filter { $0.behavior != .default }
      .map { Double($0.viewController.view.frame.width) }
  }

  /// `aClosedProjectLeavesMemory()` fails if anything holds on to a project after its window is
  /// closed.
  ///
  /// macOS itself holds on to the last window until the next key or click. None comes in a test,
  /// so the window is closed before macOS has shown it.
  @Test func aClosedProjectLeavesMemory() async throws {
    weak var document: ProjectDocument?
    weak var window: NSWindow?
    try autoreleasepool {
      let opened = try projects.openNew()
      document = opened
      window = opened.windowForSheet
      #expect(window != nil)
    }
    autoreleasepool { document?.close() }
    #expect(try await becomesTrue { document == nil && window == nil })
  }

  /// `aClosedProjectLetsGoOfItsVideo()` fails if a video goes on after its window is closed.
  ///
  /// Its pictures take hundreds of megabytes. macOS itself can hold on to the window for a while,
  /// so this holds on to a part of it too.
  @Test func aClosedProjectLetsGoOfItsVideo() async throws {
    let project = try await projects.make(with: ["a.mp4"])
    let preview = project.workspace.preview
    weak var layer: CALayer?
    let isOpen = try await becomesTrue {
      layer = (preview.next ?? preview.visible)?.screen.layer
      return layer != nil
    }
    #expect(isOpen)
    autoreleasepool { project.close() }
    #expect(try await becomesTrue { layer == nil })
  }
}
