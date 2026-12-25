// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `FileAccess` keeps the right to use a file or folder that the user has chosen.
///
/// ## Purpose
///
/// An app may only use what the user has chosen, and must say when it is done. If it never does, it
/// cannot open more files after a while. This object says it by itself, as soon as nobody needs it
/// any more.
public final class FileAccess: Sendable {
  /// `stop` gives the right back.
  ///
  /// `(() -> Void)?`. `nil` if the app had the right already, as for its own files.
  private let stop: (@Sendable () -> Void)?

  /// `init(to:start:stop:)` asks for the right.
  ///
  /// - Parameters:
  ///   - place: `URL`. The file or folder. A folder includes everything inside of it.
  ///   - start: `(URL) -> Bool`. Asks macOS for the right. `false` if there is nothing to give
  ///     back. Leave it out, except in tests.
  ///   - stop: `(URL) -> Void`. Gives the right back. Leave it out, except in tests.
  public init(
    to place: URL,
    start: (URL) -> Bool = { $0.startAccessingSecurityScopedResource() },
    stop: @escaping @Sendable (URL) -> Void = { $0.stopAccessingSecurityScopedResource() }
  ) {
    guard start(place) else {
      self.stop = nil
      return
    }
    self.stop = { stop(place) }
  }

  /// `deinit` gives the right back.
  deinit {
    stop?()
  }
}
