// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Darwin

/// `OpenFileLimit` decides how many files the app can have open at the same time.
///
/// ## Purpose
///
/// macOS stops an app at 256 open files, unless it asks for more. A project keeps all its videos
/// open, and one folder can hold more than that.
public enum OpenFileLimit {
  /// `raise()` asks for as many open files as macOS recommends at most.
  ///
  /// The app calls it once, when it starts. If macOS refuses, everything stays as it was.
  public static func raise() {
    var limit = rlimit()
    guard unsafe getrlimit(RLIMIT_NOFILE, &limit) == 0 else { return }
    limit.rlim_cur = raised(from: limit.rlim_cur, highest: limit.rlim_max)
    unsafe setrlimit(RLIMIT_NOFILE, &limit)
  }

  /// `raised(from:highest:)` says how many files to ask for.
  ///
  /// - Parameters:
  ///   - current: `UInt64`. How many may be open now.
  ///   - highest: `UInt64`. The most that macOS accepts from this user.
  /// - Returns: `UInt64`. Never less than now.
  static func raised(from current: UInt64, highest: UInt64) -> UInt64 {
    max(current, min(UInt64(OPEN_MAX), highest))
  }
}
