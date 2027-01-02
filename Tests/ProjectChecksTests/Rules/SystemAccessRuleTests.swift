// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `SystemAccessRuleTests` guards that files, the internet and time are reached in one place only.
@Suite struct SystemAccessRuleTests {
  /// `directAccessIsFound(_:)` fails if code can go around the protocols, because tests could then
  /// not replace what it uses, and the app could reach the internet without permission.
  ///
  /// - Parameter code: `String`. One line that uses the system directly.
  @Test(arguments: [
    "let session = URLSession.shared",
    "let link = NWConnection(host: \"example.com\", port: 443, using: .tls)",
    "let page = WKWebView()",
    "import MapKit",
    "let names = try FileManager.default.contentsOfDirectory(atPath: path)",
    "let handle = FileHandle(forReadingAtPath: path)",
    "let file = try FileDescriptor.open(path, .readOnly)",
    "let content = try Data(contentsOf: place)",
    "let text = try String(contentsOf: place, encoding: .utf8)",
    "let parser = XMLParser(contentsOf: place)",
    "let today = Date()",
    "let today = Date.now",
    "let today: Date = .now",
    "show(.now)",
    "return .now",
    "let start = DispatchTime.now()",
    "_ = alarm.wait(timeout: .now() + 1)",
    "try await Task.sleep(for: .seconds(1))",
    "let start = ContinuousClock.now",
    "let clock = SuspendingClock()",
  ])
  func directAccessIsFound(_ code: String) {
    let text = "\n" + code
    #expect(SystemAccessRule().lines(in: text, at: "Sources/Telemetry/A.swift") == [2])
    #expect(SystemAccessRule().lines(in: text, at: "App/A.swift") == [2])
  }

  /// `otherCodePasses(_:)` fails if the use of a protocol is taken for direct access.
  ///
  /// - Parameter code: `String`. One line that is allowed everywhere.
  @Test(arguments: [
    "let time = clock.now",
    "let time = clock?.now",
    "let time = clocks[0].now",
    "let time = Self.clock().now",
    "let start = Date(timeIntervalSince1970: 0)",
    "let start: Date",
    "let start: DispatchTime",
    "_ = alarm.wait(timeout: end)",
    "bytes.append(contentsOf: rest)",
    "let text = \"Date.now, FileManager and URLSession\"",
    "let text = \"\\(name)URLSession\\(number)\"",
    "func open(contentsOf file: any ReadableFile) { }",
    "try await clock.sleep(for: .seconds(1))",
  ])
  func otherCodePasses(_ code: String) {
    #expect(SystemAccessRule().lines(in: code, at: "Sources/Telemetry/A.swift").isEmpty)
  }

  /// `onlyTheRightPlacesAreFree()` fails if the protocols cannot be implemented, or if the
  /// exception for them reaches further than their own folder.
  @Test func onlyTheRightPlacesAreFree() {
    let code = "let session = URLSession.shared"
    for path in [
      "Sources/OverlayFoundation/System/A.swift", "Sources/ProjectChecks/A.swift",
      "Tests/TelemetryTests/A.swift",
    ] {
      #expect(SystemAccessRule().lines(in: code, at: path).isEmpty, "\(path)")
    }
    for path in ["Sources/OverlayFoundation/A.swift", "Sources/Telemetry/System/A.swift"] {
      #expect(SystemAccessRule().lines(in: code, at: path) == [1], "\(path)")
    }
  }

  /// `onlyOneFileShowsMaps()` fails if a map from Apple could load from the internet without the
  /// question before it, or if the file that asks is rejected.
  @Test func onlyOneFileShowsMaps() {
    let folder = "Sources/OverlayInterface/Information/"
    let code = "import MapKit\nlet today = Date()"
    #expect(SystemAccessRule().lines(in: code, at: folder + "AppleMap.swift") == [2])
    #expect(SystemAccessRule().lines(in: code, at: folder + "RouteMap.swift") == [1, 2])
  }
}
