// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `FileBookmark` finds a file again after the app was closed, also if the file was moved.
///
/// ## Purpose
///
/// When the app ends, macOS forgets which files the user has chosen. A bookmark can be saved with
/// the project. It contains the right to read the file, and works only for this app on this Mac.
public struct FileBookmark: Codable, Hashable, Sendable {
  /// `FoundFile` is a file that a bookmark has led to.
  ///
  /// ## Purpose
  ///
  /// The place alone is not enough, because the app may only read the file with the right to do so.
  public struct FoundFile: Sendable {
    /// `place` is where the file is now.
    ///
    /// `URL`. The real place, without links.
    public let place: URL

    /// `access` is the right to read the file.
    ///
    /// `FileAccess`. Keep it as long as the file is open.
    public let access: FileAccess

    /// `isOutdated` tells whether the file is not the one from before, or not where it was.
    ///
    /// `Bool`. `true` means that a new bookmark is needed, or the next move is not noticed.
    public let isOutdated: Bool
  }

  #if os(macOS)
    /// `making` says what a bookmark contains.
    ///
    /// `URL.BookmarkCreationOptions`. The right to read, but not to write.
    private static let making: URL.BookmarkCreationOptions = [
      .withSecurityScope, .securityScopeAllowOnlyReadAccess,
    ]

    /// `finding` says how to look for the file.
    ///
    /// `URL.BookmarkResolutionOptions`. Never asks for passwords of servers.
    private static let finding: URL.BookmarkResolutionOptions = [
      .withSecurityScope, .withoutUI, .withoutMounting,
    ]
  #else
    /// `making` says what a bookmark contains.
    ///
    /// `URL.BookmarkCreationOptions`. An iPad always includes the right to use the file.
    private static let making: URL.BookmarkCreationOptions = []

    /// `finding` says how to look for the file.
    ///
    /// `URL.BookmarkResolutionOptions`. Never asks for passwords of servers.
    private static let finding: URL.BookmarkResolutionOptions = [.withoutUI, .withoutMounting]
  #endif

  /// `threads` wait for macOS.
  ///
  /// `WaitingThreads`. Several, because a server that does not answer can take long.
  private static let threads = WaitingThreads(count: 4)

  /// `data` is what macOS wrote down about the file.
  ///
  /// `Data`. Less than a kilobyte.
  private let data: Data

  /// `init(_:)` makes a bookmark, or `nil` if macOS cannot do it.
  ///
  /// - Parameter place: `URL`. A file that the app may read at the moment.
  public init?(_ place: URL) async {
    let data = await Self.threads.run { try? place.bookmarkData(options: Self.making) }
    guard let data else { return nil }
    self.data = data
  }

  /// `find()` looks for the file.
  ///
  /// macOS looks at the old place first. If nothing is there, it looks for the file itself,
  /// whatever its name is now.
  ///
  /// - Returns: `FoundFile?`. `nil` if the file is gone, if its disk is not connected, or if the
  ///   bookmark was made on another Mac.
  public func find() async -> FoundFile? {
    await Self.threads.run {
      var isOutdated = false
      let place = try? URL(
        resolvingBookmarkData: data, options: Self.finding, bookmarkDataIsStale: &isOutdated)
      return place.map {
        FoundFile(place: $0, access: FileAccess(to: $0), isOutdated: isOutdated)
      }
    }
  }
}
