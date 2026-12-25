// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// `ProjectReader` reads the files of a project from the disk.
///
/// ## Purpose
///
/// Keeps the rules free from file access, so that they can be tested with a few lines of text.
struct ProjectReader {
  /// `textExtensions` holds the endings of files whose content is read.
  ///
  /// `Set<String>`. All other files, such as pictures and videos, are only known by their path.
  private static let textExtensions: Set<String> = [
    "h", "md", "metal", "pbxproj", "plist", "swift", "xcconfig", "xcstrings",
  ]

  /// `root` is the folder of the project.
  ///
  /// `URL`. The folder that contains `Package.swift`.
  let root: URL

  /// `read()` reads all files at the same time.
  ///
  /// The files are divided between the processor cores.
  ///
  /// - Returns: `Project`. The files sorted by path, without hidden files and build output.
  /// - Throws: `CocoaError` if there is no `Package.swift`, or if a file or a folder cannot be
  ///   read.
  func read() async throws -> Project {
    let paths = try paths()
    return try await withThrowingTaskGroup(of: ProjectFile.self) { group in
      for path in paths {
        group.addTask { try file(at: path) }
      }
      let files = try await group.reduce(into: []) { $0.append($1) }
      return Project(files: files.sorted { $0.path < $1.path })
    }
  }

  /// `paths()` lists the files of the project.
  ///
  /// - Returns: `[String]`. Paths relative to ``root``, in any order.
  /// - Throws: `CocoaError` if there is no `Package.swift`, or if a folder cannot be read.
  private func paths() throws -> [String] {
    var failure: (any Error)?
    let entries = FileManager.default.enumerator(
      at: root, includingPropertiesForKeys: [.isRegularFileKey],
      options: [.skipsHiddenFiles, .producesRelativePathURLs]
    ) { _, error in
      failure = error
      return false
    }
    var found: [String] = []
    while let entry = entries?.nextObject() as? URL {
      if entry.lastPathComponent == "DerivedData" {
        entries?.skipDescendants()
      } else if try entry.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
        found.append(entry.relativePath)
      }
    }
    if let failure {
      throw failure
    }
    guard found.contains("Package.swift") else {
      let missing = root.appending(path: "Package.swift")
      throw CocoaError(.fileReadNoSuchFile, userInfo: [NSURLErrorKey: missing])
    }
    return found
  }

  /// `file(at:)` reads one file.
  ///
  /// - Parameter path: `String`. Where the file is, relative to ``root``.
  /// - Returns: `ProjectFile`. Has an empty text if the file is of a kind that no rule reads.
  /// - Throws: `CocoaError` if the file cannot be read, or if its text is not UTF-8.
  private func file(at path: String) throws -> ProjectFile {
    let url = root.appending(path: path)
    let isText = Self.textExtensions.contains(url.pathExtension)
    return ProjectFile(path: path, text: isText ? try String(contentsOf: url, encoding: .utf8) : "")
  }
}
