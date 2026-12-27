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
/// The tests run inside the finished app.
@MainActor @Suite struct WindowTests {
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
