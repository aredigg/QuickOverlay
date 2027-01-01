// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ConstructRule` forbids code that hides faults or supports old systems.
///
/// ## Purpose
///
/// Keeps out shortcuts that the compiler accepts, but that can crash the app or silence a warning.
struct ConstructRule: ProjectRule {
  /// `forbiddenWords` explains why some words must not be used.
  ///
  /// `[String: String]`. The reason for each word, written with its number sign or at sign.
  private static let forbiddenWords: [String: String] = {
    let old = "The app runs on macOS 27 and newer only. Remove the code for other systems."
    let silenced = "This silences the compiler. Fix the cause instead."
    return [
      "#available": old, "#unavailable": old, "@available": old,
      "@diagnose": silenced, "@preconcurrency": silenced, "@unchecked": silenced,
      "#pragma": silenced, "maybe_unused": silenced,
      "Process": "The app does not start other programs. Use Apple's frameworks.",
    ]
  }()

  /// `exceptions` are the files that need a forbidden word.
  ///
  /// `[String: Set<String>]`. The words for each path. Only macOS's own tool can make a real disk
  /// for tests, and the app does not contain this file.
  private static let exceptions: [String: Set<String>] = [
    "Tests/TestSupport/TestDisk.swift": ["Process"]
  ]

  /// `findings(in:)` looks for forbidden words and for forced code.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. One for each place, in the order of the files.
  func findings(in project: Project) -> [Finding] {
    project.files.flatMap { file in
      let code = file.source?.code ?? []
      let exceptions = Self.exceptions[file.path] ?? []
      return code.indices.filter { !exceptions.contains(code[$0].text) }.compactMap { index in
        message(at: index, in: code).map {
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
  /// - Returns: `String?`. What is wrong, or `nil` if the place is fine.
  private func message(at index: Int, in code: [Token]) -> String? {
    let token = code[index]
    switch token.kind {
    case .word where token.text == "nonisolated" || token.text == "unowned":
      let isUnsafe = code[index...].dropFirst().prefix(2).map(\.text) == ["(", "unsafe"]
      return isUnsafe ? "This switches off a safety check. Protect the value instead." : nil
    case .word, .attribute, .directive:
      return Self.forbiddenWords[token.text]
    case .symbol where isForced(at: index, in: code):
      return "This crashes the app if it fails. Handle the failure, or use #require in a test."
    default:
      return nil
    }
  }

  /// `isForced(at:in:)` tells if an exclamation mark forces something to succeed.
  ///
  /// - Parameters:
  ///   - index: `Int`. The place of an operator or punctuation mark.
  ///   - code: `[Token]`. The whole file without comments.
  /// - Returns: `Bool`. `true` directly after a value, a type, `try` or `as`. `false` for the
  ///   operators `!`, `!=` and `!==`, which have a space or an opening bracket before them.
  private func isForced(at index: Int, in code: [Token]) -> Bool {
    let mark = code[index]
    guard index > 0, mark.followsDirectly, mark.text.contains("!") else { return false }
    let previous = code[index - 1]
    return switch previous.kind {
    case .symbol: [")", "]", "}"].contains(previous.text)
    default: true
    }
  }
}
