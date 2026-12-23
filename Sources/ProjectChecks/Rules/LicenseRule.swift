// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `LicenseRule` requires the license notice at the top of every source file.
///
/// ## Purpose
///
/// The Mozilla Public License asks for it, and a file that is copied elsewhere keeps its terms.
struct LicenseRule: ProjectRule {
  /// `notice` holds the lines that must stand at the top.
  ///
  /// `[String]`. The short form from Exhibit A of the license, written as Swift comments.
  static let notice = [
    "// This Source Code Form is subject to the terms of the Mozilla Public",
    "// License, v. 2.0. If a copy of the MPL was not distributed with this",
    "// file, You can obtain one at https://mozilla.org/MPL/2.0/.",
  ]

  /// `sourceExtensions` holds the endings of files that need the notice.
  ///
  /// `Set<String>`. File types that contain code and allow comments.
  private static let sourceExtensions: Set<String> = ["h", "metal", "swift", "xcconfig"]

  /// `linesAbove(in:)` tells how many lines stand above the notice.
  ///
  /// - Parameter file: `ProjectFile`. A source file.
  /// - Returns: `Int`. 1 for the package manifest, where Swift requires the version of its tools on
  ///   the first line. 0 for all other files.
  static func linesAbove(in file: ProjectFile) -> Int {
    file.path == "Package.swift" ? 1 : 0
  }

  /// `findings(in:)` looks for source files without the notice.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. One for each file where the notice is missing, changed or moved.
  func findings(in project: Project) -> [Finding] {
    project.files
      .filter { Self.sourceExtensions.contains($0.fileExtension) }
      .filter { file in
        file.text.split(separator: "\n", omittingEmptySubsequences: false)
          .dropFirst(Self.linesAbove(in: file)).prefix(Self.notice.count).map(String.init)
          != Self.notice
      }
      .map { file in
        Finding(
          path: file.path,
          position: SourcePosition(line: 1, column: 1),
          message: "The file must start with the license notice, exactly as in LicenseRule."
        )
      }
  }
}
