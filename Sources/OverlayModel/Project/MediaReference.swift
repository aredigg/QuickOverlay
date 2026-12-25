// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `MediaReference` says which file belongs to a project.
///
/// ## Purpose
///
/// A project does not hold its videos, because they are far too large. It only knows where they
/// are.
public struct MediaReference: Hashable, Identifiable, Sendable {
  /// `id` stands for this file, wherever it is.
  ///
  /// `UUID`. Stays the same if the file is moved.
  public let id = UUID()

  /// `place` is where the file is.
  ///
  /// `URL`. The real place, without links.
  public let place: URL

  /// `init(_:)` creates a reference to a file that is new in the project.
  ///
  /// - Parameter place: `URL`. Where the file is.
  public init(_ place: URL) {
    self.place = place
  }
}
