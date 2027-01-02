// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `PlacementMode` is a way to place items on a picture.
///
/// ## Purpose
///
/// Some users want to decide about every single unit, and others want to have everything lined up
/// without thinking about it. Each item remembers how it was placed, because this decides where it
/// belongs on a video of another shape.
public enum PlacementMode: String, Codable, Sendable, CaseIterable {
  /// `free` is anywhere.
  case free

  /// `grid` is in rows and columns.
  case grid

  /// `position` is in a corner, at an edge or in the center, stacked with others.
  case position

  /// `name` is what the user reads.
  ///
  /// `LocalizedStringResource`. In the language of the app.
  public var name: LocalizedStringResource {
    switch self {
    case .free: .placementFree
    case .grid: .placementGrid
    case .position: .placementPosition
    }
  }
}
