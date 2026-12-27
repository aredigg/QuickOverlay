// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import IOKit.pwr_mgt

/// `WakefulReasons` tells why this process keeps the display awake.
///
/// ## Purpose
///
/// Nobody can see this in the app itself. Only macOS knows it, and shows the same with the command
/// `pmset -g assertions`.
public enum WakefulReasons {
  /// `now()` asks macOS.
  ///
  /// - Returns: `[String]`. One for each object that keeps the display awake. Empty if it can go
  ///   dark.
  public static func now() -> [String] {
    var answer: Unmanaged<CFDictionary>?
    guard unsafe IOPMCopyAssertionsByProcess(&answer) == kIOReturnSuccess else { return [] }
    let all = unsafe answer?.takeRetainedValue() as? [Int32: [[String: Any]]]
    let own = all?[ProcessInfo.processInfo.processIdentifier] ?? []
    return own.filter {
      $0[kIOPMAssertionTypeKey] as? String == kIOPMAssertPreventUserIdleDisplaySleep
    }
    .compactMap { $0[kIOPMAssertionNameKey] as? String }
  }
}
