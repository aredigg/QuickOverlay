// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Synchronization

/// `DiskCourtesy` lets a player use the disk first.
///
/// ## Purpose
///
/// A hard disk serves whoever asks most. Eight requests for telemetry at the same time can stop a
/// video for many seconds. With one at a time, it goes on. Lower priorities would not help: they
/// make everything slow on a fast disk too.
public final class DiskCourtesy: Sendable {
  /// `largestCount` is how many pieces are read at the same time if nobody else needs the disk.
  ///
  /// `Int`. A network drive needs as long for eight as for one.
  private static let largestCount = 8

  /// `isNeeded` tells if a player needs the disk.
  ///
  /// `Atomic<Bool>`. Looked at before each piece.
  private let isNeeded = Atomic(false)

  /// `count` is how many pieces may be read at the same time.
  ///
  /// `Int`. It can change at any time.
  var count: Int { isNeeded.load(ordering: .relaxed) ? 1 : Self.largestCount }

  /// `init()` starts with a disk that no player needs.
  public init() {}

  /// `giveWay(_:)` tells what the player does.
  ///
  /// - Parameter isNeeded: `Bool`. If `true`, it needs the disk. What is being read already is
  ///   finished first.
  public func giveWay(_ isNeeded: Bool) {
    self.isNeeded.store(isNeeded, ordering: .relaxed)
  }
}
