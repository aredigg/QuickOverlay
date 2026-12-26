// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import UniformTypeIdentifiers

/// `FileSearch` finds files of certain kinds in the folders that the user has chosen.
///
/// ## Purpose
///
/// A memory card holds much more than videos: small copies, pictures and hidden files. People drop
/// the whole card on the app, and expect that it takes what it can use.
public struct FileSearch: Sendable {
  /// `Findings` is what a search has found.
  ///
  /// ## Purpose
  ///
  /// A folder that cannot be read is no reason to hide the content of all others.
  public struct Findings: Sendable {
    /// `files` are the files that were found or chosen.
    ///
    /// `[URL]`. Each one only once, by its real place, and sorted by name as in the Finder. The
    /// order does not depend on how the files were chosen.
    public let files: [URL]

    /// `chosen` are those files that the user has pointed to.
    ///
    /// `Set<URL>`. All others were found in folders.
    public let chosen: Set<URL>

    /// `problems` tells which folders could not be read.
    ///
    /// `[URL: FileError]`. The reason by the place of the folder. Empty if all went well.
    public let problems: [URL: FileError]
  }

  /// `kinds` are the kinds of files to look for.
  ///
  /// `[UTType]`. More special kinds belong to them too.
  private let kinds: [UTType]

  /// `init(_:)` creates a search.
  ///
  /// - Parameter kinds: `[UTType]`. The kinds of files to look for in folders. The name of a file
  ///   decides, because looking into each one would take long.
  public init(_ kinds: [UTType]) {
    self.kinds = kinds
  }

  /// `files(in:ofSizes:)` looks through folders, and through all folders inside of them.
  ///
  /// Hidden files are left out, and so is everything inside of apps, projects and photo libraries.
  /// If the task is cancelled, this ends soon.
  ///
  /// - Parameters:
  ///   - places: `[URL]`. Files and folders. Files are always among the findings, whatever they
  ///     are, so that opening them can tell what is wrong.
  ///   - sizes: `Set<Int>?`. Only files in folders that have one of these lengths in bytes are
  ///     found. All of them if it is left out.
  /// - Returns: `Findings`. What there is.
  public func files(in places: [URL], ofSizes sizes: Set<Int>? = nil) async -> Findings {
    await WaitingThreads(count: 1).run { search(places, sizes) }
  }

  /// `search(_:_:)` looks through folders, and waits until the disk has answered.
  ///
  /// - Parameters:
  ///   - places: `[URL]`. Files and folders.
  ///   - sizes: `Set<Int>?`. The lengths that files in folders can have. `nil` for any length.
  /// - Returns: `Findings`. What there is.
  private func search(_ places: [URL], _ sizes: Set<Int>?) -> Findings {
    var chosen: Set<URL> = []
    var found: Set<URL> = []
    var problems: [URL: FileError] = [:]
    var endings: [String: Bool] = [:]
    for place in places.map(Self.realPlace) {
      guard Self.isFolder(place) else {
        chosen.insert(place)
        continue
      }
      let content = FileManager.default.enumerator(
        at: place, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
        options: [.skipsHiddenFiles, .skipsPackageDescendants]
      ) { folder, error in
        problems[folder] = FileError(error)
        return true
      }
      while !Task.isCancelled, let file = content?.nextObject() as? URL {
        let ending = file.pathExtension
        let isWanted = endings[ending] ?? isWanted(ending)
        endings[ending] = isWanted
        if isWanted, Self.isFile(file, ofSizes: sizes) { found.insert(file) }
      }
    }
    return Findings(files: Self.sorted(found.union(chosen)), chosen: chosen, problems: problems)
  }

  /// `isWanted(_:)` tells whether files with an ending are looked for.
  ///
  /// - Parameter ending: `String`. The last part of a name, without the dot.
  /// - Returns: `Bool`. `false` if macOS does not know the ending.
  private func isWanted(_ ending: String) -> Bool {
    guard let kind = UTType(filenameExtension: ending) else { return false }
    return kinds.contains { kind.conforms(to: $0) }
  }

  /// `realPlace(of:)` finds the one address that a file has, although many lead to it.
  ///
  /// - Parameter place: `URL`. May lead over links, and be written with other capital letters.
  /// - Returns: `URL`. The same address if there is no file.
  private static func realPlace(of place: URL) -> URL {
    let target = place.resolvingSymlinksInPath()
    let path = try? target.resourceValues(forKeys: [.canonicalPathKey]).canonicalPath
    return path.map { URL(filePath: $0) } ?? target
  }

  /// `isFolder(_:)` tells whether the user can look into something.
  ///
  /// - Parameter place: `URL`. Where it is.
  /// - Returns: `Bool`. `false` also for a folder that looks like a file, such as an app.
  private static func isFolder(_ place: URL) -> Bool {
    let details = try? place.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
    return details?.isDirectory == true && details?.isPackage != true
  }

  /// `isFile(_:ofSizes:)` tells whether something is a file of its own.
  ///
  /// - Parameters:
  ///   - place: `URL`. Where it is.
  ///   - sizes: `Set<Int>?`. The lengths that it can have. `nil` for any length.
  /// - Returns: `Bool`. `false` for folders, and for links to files at other places.
  private static func isFile(_ place: URL, ofSizes sizes: Set<Int>?) -> Bool {
    let details = try? place.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
    guard details?.isRegularFile == true else { return false }
    guard let sizes else { return true }
    return details?.fileSize.map(sizes.contains) == true
  }

  /// `sorted(_:)` puts files in the order that people expect.
  ///
  /// - Parameter files: `Set<URL>`. The files.
  /// - Returns: `[URL]`. Sorted by the names of their folders, and then by their own.
  private static func sorted(_ files: Set<URL>) -> [URL] {
    files.map { (place: $0, names: $0.pathComponents) }
      .sorted { first, second in
        guard let (one, other) = zip(first.names, second.names).first(where: { $0 != $1 }) else {
          return first.names.count < second.names.count
        }
        return one.localizedStandardCompare(other) == .orderedAscending
      }
      .map(\.place)
  }
}
