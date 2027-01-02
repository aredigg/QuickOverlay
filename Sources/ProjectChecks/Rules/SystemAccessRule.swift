// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `SystemAccessRule` forbids code that reaches files, the internet or the time directly.
///
/// ## Purpose
///
/// Protocols only help tests if all code uses them. The rule also guards privacy: there is a single
/// way from the app to the internet, so nothing can be sent unnoticed.
struct SystemAccessRule: ProjectRule {
  /// `freeFolders` holds the places where direct access is right.
  ///
  /// `[String]`. The implementation of the protocols, the tool for developers, and the tests.
  private static let freeFolders = [
    "Sources/OverlayFoundation/System/", "Sources/ProjectChecks/", "Tests/",
  ]

  /// `files` tells how to reach a file.
  ///
  /// `String`. The message for code that opens files directly.
  private static let files =
    "Files are reached through the protocols in OverlayFoundation/System, so tests can replace them."

  /// `internet` tells how to reach the internet.
  ///
  /// `String`. The message for code that connects directly.
  private static let internet =
    "The internet is reached through `WebClient` only, so nothing can be sent unnoticed."

  /// `maps` tells who shows maps from Apple.
  ///
  /// `String`. The message for all other code that uses them.
  private static let maps =
    "Maps from Apple are shown by `AppleMap` only, which waits until the user has agreed."

  /// `mapFile` is the only file that can use maps from Apple.
  ///
  /// `String`. They load from the internet by themselves.
  private static let mapFile = "Sources/OverlayInterface/Information/AppleMap.swift"

  /// `time` tells where time comes from.
  ///
  /// `String`. The message for code that asks for the time, or waits, directly.
  private static let time =
    "Time comes from a clock that the object receives, so tests can replace it."

  /// `directTypes` holds the types that give direct access.
  ///
  /// `[String: String]`. The message for each type.
  private static let directTypes = [
    "FileDescriptor": files, "FileHandle": files, "FileManager": files,
    "InputStream": files, "OutputStream": files,
    "NWConnection": internet, "NetworkConnection": internet, "URLSession": internet,
    "WKWebView": internet, "WebPage": internet, "MapKit": maps,
    "ContinuousClock": time, "SuspendingClock": time,
  ]

  /// `timeTypes` holds the types that know what time it is.
  ///
  /// `[String]`. They can also hold another time, so only their `now` is forbidden.
  private static let timeTypes = ["Date", "DispatchTime", "DispatchWallTime"]

  /// `findings(in:)` looks for direct access outside of the places where it is right.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. One for each place, in the order of the files.
  func findings(in project: Project) -> [Finding] {
    project.files.flatMap { file -> [Finding] in
      guard !Self.freeFolders.contains(where: file.path.hasPrefix) else { return [] }
      let code = file.source?.code ?? []
      return code.indices.compactMap { index in
        guard file.path != Self.mapFile || code[index].text != "MapKit" else { return nil }
        return message(at: index, in: code).map {
          Finding(path: file.path, position: code[index].position, message: $0)
        }
      }
    }
  }

  /// `message(at:in:)` judges one piece of code.
  ///
  /// - Parameters:
  ///   - index: `Int`. The place to judge.
  ///   - code: `[Token]`. The whole file without comments.
  /// - Returns: `String?`. What to do instead, or `nil` if the place is fine.
  private func message(at index: Int, in code: [Token]) -> String? {
    guard code[index].kind == .word else { return nil }
    let before = code[..<index].suffix(2).map(\.text)
    let after = code[index...].dropFirst().prefix(2).map(\.text)
    return switch code[index].text {
    case "Date" where after == ["(", ")"]: Self.time
    case "now" where Self.timeTypes.contains { before == [$0, "."] }: Self.time
    case "now" where isShortened(at: index, in: code): Self.time
    case "sleep" where before == ["Task", "."]: Self.time
    case "contentsOf" where before.last == "(" && before.first?.first?.isUppercase == true:
      Self.files
    case let word: Self.directTypes[word]
    }
  }

  /// `isShortened(at:in:)` tells if a name is written without its type, as in `= .now`.
  ///
  /// - Parameters:
  ///   - index: `Int`. The place of the name.
  ///   - code: `[Token]`. The whole file without comments.
  /// - Returns: `Bool`. `false` if there is no dot, or if the dot belongs to a value before it, on
  ///   the same line or on the line above.
  private func isShortened(at index: Int, in code: [Token]) -> Bool {
    guard index > 1, code[index - 1].text == "." else { return false }
    let dot = code[index - 1]
    let previous = code[index - 2]
    let endsValue = previous.kind != .symbol || ")]}?!".contains(previous.text)
    return !(endsValue && (dot.followsDirectly || dot.isFirstOnLine))
  }
}
