// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `ProjectFile` is a project in the form in which it is saved.
///
/// ## Purpose
///
/// Keeps the format in one place. The user sees one file, but it is a folder, so that pictures can
/// lie beside the text.
public struct ProjectFile: Codable {
  /// `Header` is the part of a file that every version of the app understands.
  ///
  /// ## Purpose
  ///
  /// The rest may look completely different in a later version.
  private struct Header: Decodable {
    /// `version` is the version of the format.
    ///
    /// `Int`. Higher for later ones.
    let version: Int
  }

  /// `newestVersion` is the version of the format that this app writes.
  ///
  /// `Int`. Grows when earlier versions of the app would misunderstand the file.
  private static let newestVersion = 1

  /// `name` is what the text is called inside the folder.
  ///
  /// `String`. The user sees it only by looking into the folder on purpose.
  private static let name = "Project.json"

  /// `version` is the version of the format.
  ///
  /// `Int`. See `newestVersion`.
  private let version: Int

  /// `project` is what the user has made.
  ///
  /// `ProjectSnapshot`. All of it, without the videos.
  public let project: ProjectSnapshot

  /// `init(_:)` prepares a project for saving.
  ///
  /// - Parameter project: `ProjectSnapshot`. What the user has made.
  public init(_ project: ProjectSnapshot) {
    version = Self.newestVersion
    self.project = project
  }

  /// `init(_:)` reads a project.
  ///
  /// - Parameter package: `FileWrapper`. What is on the disk.
  /// - Throws: `ProjectFileError` if it is damaged, or made by a later version of the app.
  public init(_ package: FileWrapper) throws(ProjectFileError) {
    let file = package.isDirectory ? package.fileWrappers?[Self.name] : nil
    guard let file, file.isRegularFile, let text = file.regularFileContents,
      let header = try? JSONDecoder().decode(Header.self, from: text)
    else { throw .damaged }
    guard header.version <= Self.newestVersion else { throw .newer }
    guard let content = try? JSONDecoder().decode(Self.self, from: text),
      content.project.isPossible
    else { throw .damaged }
    self = content
  }

  /// `package()` creates what is written to the disk.
  ///
  /// The text is the same if the project is the same, and people can read it.
  ///
  /// - Returns: `FileWrapper`. A folder that looks like one file to the user.
  /// - Throws: `ProjectFileError` if a value cannot be written.
  public func package() throws(ProjectFileError) -> FileWrapper {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    guard let text = try? encoder.encode(self) else { throw .unsavable }
    let file = FileWrapper(regularFileWithContents: text)
    return FileWrapper(directoryWithFileWrappers: [Self.name: file])
  }
}
