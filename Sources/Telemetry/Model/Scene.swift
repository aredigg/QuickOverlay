// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `Scene` is a kind of surroundings that a camera can recognize.
///
/// ## Purpose
///
/// Cameras tell for each picture how likely every one of these is.
public enum Scene: String, Sendable, CaseIterable {
  /// `snow` is a landscape in winter.
  case snow

  /// `urban` is a town, with streets and houses.
  case urban

  /// `indoor` is the inside of a building.
  case indoor

  /// `water` is the sea, a lake, or below the surface.
  case water

  /// `vegetation` is a forest, a field or a garden.
  case vegetation

  /// `beach` is sand beside water.
  case beach
}
