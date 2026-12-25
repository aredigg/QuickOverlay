// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing

@testable import QuickOverlay

/// `WindowTests` guards the windows in which projects are shown.
///
/// The tests run inside the finished app.
@MainActor @Suite struct WindowTests {
  /// `openProject()` does what the command "New Project" does.
  ///
  /// - Returns: `ProjectDocument`. The new project. Its window is open.
  /// - Throws: `ExpectationFailedError` if there is no new project.
  private func openProject() throws -> ProjectDocument {
    let before = NSDocumentController.shared.documents
    NSDocumentController.shared.newDocument(nil)
    let new = NSDocumentController.shared.documents.filter { !before.contains($0) }
    return try #require(new.first as? ProjectDocument)
  }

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
    let projects = try [openProject(), openProject(), openProject()]
    defer { for project in projects { project.close() } }
    let frames = projects.compactMap(\.windowForSheet?.frame)
    #expect(Set(frames.map(\.minX)).count == 3 && Set(frames.map(\.maxY)).count == 3)
  }

  /// `theContentAlwaysFits()` fails if a window can be made so small that something is cut off.
  @Test func theContentAlwaysFits() async throws {
    let project = try openProject()
    defer { project.close() }
    let window = try #require(project.windowForSheet)
    #expect(
      try await becomesTrue {
        window.contentMinSize.width >= 640 && window.contentMinSize.height >= 400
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
      let opened = try openProject()
      document = opened
      window = opened.windowForSheet
      #expect(window != nil)
    }
    autoreleasepool { document?.close() }
    #expect(try await becomesTrue { document == nil && window == nil })
  }
}
