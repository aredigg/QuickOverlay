// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `MovieIdentity` tells a video from all others, wherever its file is and whatever its name is.
///
/// ## Purpose
///
/// Cameras use the same names again and again, and people rename and move their files. A project
/// must find the right video in spite of that, and notice a wrong one.
public struct MovieIdentity: Codable, Hashable, Sendable {
  /// `size` is the length of the file.
  ///
  /// `Int`. In bytes. Most other videos can be ruled out by it, without opening them.
  public let size: Int

  /// `fingerprint` stands for the index of the video.
  ///
  /// `Data`. The index holds the time of the recording, and the size of every single picture.
  /// `ByteView` calculates this value.
  private let fingerprint: Data

  /// `init(size:fingerprint:)` describes a video.
  ///
  /// - Parameters:
  ///   - size: `Int`. The length of the file in bytes.
  ///   - fingerprint: `Data`. Stands for its index.
  public init(size: Int, fingerprint: Data) {
    self.size = size
    self.fingerprint = fingerprint
  }
}
