// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ProjectFile` is one file of the project.
///
/// ## Purpose
///
/// Gives the rules the path, the text and, for Swift files, the parts of the code.
struct ProjectFile: Sendable {
  /// `path` is where the file is.
  ///
  /// `String`. Relative to the folder of the project, with `/` between the folders.
  let path: String

  /// `text` is the content of the file.
  ///
  /// `String`. Empty if the file is not text.
  let text: String

  /// `swift` is the content of a Swift file, taken apart.
  ///
  /// `SwiftFile?`. `nil` for all other files.
  let swift: SwiftFile?

  /// `init(path:text:)` takes the file apart if it contains Swift.
  ///
  /// - Parameters:
  ///   - path: `String`. Where the file is, relative to the folder of the project.
  ///   - text: `String`. The content of the file, or an empty text if it is not text.
  init(path: String, text: String) {
    self.path = path
    self.text = text
    swift = path.hasSuffix(".swift") ? SwiftParser.file(from: text) : nil
  }

  /// `fileExtension` is the ending of the file name.
  ///
  /// `String`. Without the dot. Empty if there is none.
  var fileExtension: String {
    let name = path.split(separator: "/").last ?? ""
    return name.contains(".") ? String(name.split(separator: ".").last ?? "") : ""
  }

  /// `lines` holds the content line by line.
  ///
  /// `[Substring]`. Includes empty lines, so that the first line has the number 1.
  var lines: [Substring] {
    text.split(separator: "\n", omittingEmptySubsequences: false)
  }

  /// `isTest` tells if the file belongs to the tests.
  ///
  /// `Bool`. `true` for everything in the folder `Tests`.
  var isTest: Bool {
    path.hasPrefix("Tests/")
  }

  /// `module` is the module that the file belongs to or tests.
  ///
  /// `String?`. The name of its folder without the ending `Tests`, `App` for the Mac app, and `nil`
  /// for files outside of these folders.
  var module: String? {
    let folders = path.split(separator: "/").dropLast()
    return switch folders.first {
    case "App": "App"
    case "Sources": folders.dropFirst().first.map(String.init)
    case "Tests": folders.dropFirst().first { $0.hasSuffix("Tests") }.map { String($0.dropLast(5)) }
    default: nil
    }
  }
}
