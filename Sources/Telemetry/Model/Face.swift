// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `Face` is a face that the camera found in a picture.
///
/// ## Purpose
///
/// Lets an item follow a person, or show how many there are. The place is a share of the picture,
/// so it fits to every size.
public struct Face: Hashable, Sendable {
  /// `number` tells the faces of a recording apart.
  ///
  /// `Int`. The same person keeps it while the camera can follow the face.
  public let number: Int

  /// `x` is how far the face is from the left edge.
  ///
  /// `Double`. As a share of the width of the picture.
  public let x: Double

  /// `y` is how far the face is from the upper edge.
  ///
  /// `Double`. As a share of the height of the picture.
  public let y: Double

  /// `width` is how wide the face is.
  ///
  /// `Double`. As a share of the width of the picture.
  public let width: Double

  /// `height` is how high the face is.
  ///
  /// `Double`. As a share of the height of the picture.
  public let height: Double

  /// `confidence` tells how sure the camera is that this is a face.
  ///
  /// `Double?`. From 0 to 1. `nil` if the model does not tell.
  public let confidence: Double?

  /// `smile` tells how likely it is that the person smiles.
  ///
  /// `Double?`. From 0 to 1. `nil` if the model does not tell.
  public let smile: Double?

  /// `blink` tells how likely it is that the eyes are closed.
  ///
  /// `Double?`. From 0 to 1. `nil` if the model does not tell.
  public let blink: Double?
}
