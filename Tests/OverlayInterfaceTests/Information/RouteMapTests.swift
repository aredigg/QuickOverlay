// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import SwiftUI
import Telemetry
import TelemetryAnalysis
import TestSupport
import Testing

@testable import OverlayInterface

/// `RouteMapTests` guards that nobody learns where a video was recorded without permission.
@MainActor @Suite struct RouteMapTests {
  /// `names(in:)` lists the types of the views inside.
  ///
  /// - Parameter view: `NSView`. Where to look.
  /// - Returns: `[String]`. At all depths.
  private func names(in view: NSView) -> [String] {
    view.subviews.flatMap { ["\(type(of: $0))"] + names(in: $0) }
  }

  /// `nothingIsLoadedWithoutPermission()` fails if a map from Apple appears before the user has
  /// agreed.
  ///
  /// - Throws: `any Error`. If the recording cannot be read.
  @Test func nothingIsLoadedWithoutPermission() async throws {
    var recording = TestRecording()
    recording.sensors = [.speed]
    let video = JoinedVideo([try await RecordedVideo(MemoryFile(recording.file(0..<2)))])
    let measured = try await video.measurements(of: RouteSummary.kinds).values
    let line = try #require(RouteSummary(of: measured, lasting: video.length)?.line)
    let view = NSHostingView(rootView: VStack { RouteMap(of: line) })
    let window = TestWindow(with: view, left: 120)
    defer { window.close() }
    try await Task.sleep(for: .milliseconds(200))
    let names = names(in: view)
    #expect(!names.isEmpty && !names.contains { $0.contains("Map") }, "\(names)")
  }
}
