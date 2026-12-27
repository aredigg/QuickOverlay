// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// `AwakeDisplay` keeps the display from going dark.
///
/// ## Purpose
///
/// Nobody touches the Mac while watching a video. macOS would then turn off the display after some
/// minutes. This works as long as the object exists, so nobody can forget to end it.
public final class AwakeDisplay {
  /// `activity` stands for the promise of macOS.
  ///
  /// `any NSObjectProtocol`. It must be given back.
  private let activity: any NSObjectProtocol

  /// `init(for:)` keeps the display awake from now on.
  ///
  /// - Parameter reason: `String`. What for, such as "playback". Only people who ask macOS see it,
  ///   with the command `pmset -g assertions`. So it is never translated.
  public init(for reason: String) {
    activity = ProcessInfo.processInfo.beginActivity(
      options: [.userInitiated, .idleDisplaySleepDisabled], reason: reason)
  }

  /// `deinit` lets the display go dark again.
  deinit { ProcessInfo.processInfo.endActivity(activity) }
}
