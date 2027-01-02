// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `ChosenPart` is the part of a recording that the user wants to have.
///
/// ## Purpose
///
/// Most recordings are longer than what is worth showing. Only this part is exported, and the
/// recording itself is never changed.
public struct ChosenPart: Codable, Hashable, Sendable {
  /// `first` is when the first picture of the part appears.
  ///
  /// `VideoTime?`. `nil` for the beginning of the recording.
  public private(set) var first: VideoTime?

  /// `last` is when the last picture of the part appears.
  ///
  /// `VideoTime?`. This picture belongs to the part. `nil` for the end of the recording.
  public private(set) var last: VideoTime?

  /// `init()` chooses the whole recording.
  public init() {}

  /// `isWhole` tells if nothing is left out.
  ///
  /// `Bool`. `true` if neither end is marked.
  public var isWhole: Bool { first == nil && last == nil }

  /// `isPossible` tells if the first picture is not after the last one.
  ///
  /// `Bool`. `false` if a file was damaged.
  var isPossible: Bool {
    let ends = [first, last].compactMap(\.self)
    return ends == ends.sorted() && ends.allSatisfy { $0.nanoseconds >= 0 }
  }

  /// `begin(at:)` marks the first picture.
  ///
  /// - Parameter time: `VideoTime?`. When it appears. If it is after the last one, the part goes on
  ///   to the end of the recording. `nil` for the beginning.
  public mutating func begin(at time: VideoTime?) {
    first = time
    if let time, let last, last < time { self.last = nil }
  }

  /// `end(at:)` marks the last picture.
  ///
  /// - Parameter time: `VideoTime?`. When it appears. If it is before the first one, the part
  ///   starts at the beginning of the recording. `nil` for the end.
  public mutating func end(at time: VideoTime?) {
    last = time
    if let time, let first, first > time { self.first = nil }
  }
}
