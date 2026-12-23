// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// `ProjectFolder` gives tests access to the documents of this project.
///
/// ## Purpose
///
/// Some tests guard what is written in the documents themselves, not only code.
enum ProjectFolder {
  /// `text(of:)` reads a document.
  ///
  /// - Parameter name: `String`. A file in the main folder of the project.
  /// - Returns: `String`. The whole content.
  /// - Throws: Errors from Foundation if the file cannot be read.
  static func text(of name: String) throws -> String {
    let root = URL(filePath: #filePath).appending(path: "../../../").standardizedFileURL
    return try String(contentsOf: root.appending(path: name), encoding: .utf8)
  }
}
