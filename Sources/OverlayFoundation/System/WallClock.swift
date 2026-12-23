// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `WallClock` tells the date and the time of day.
///
/// ## Purpose
///
/// An object that needs the date receives a clock when it is created. Tests give it a clock that
/// stands still, so the result does not depend on the day they are run. Waiting and measuring have
/// a protocol already, which is Swift's own `Clock`.
public protocol WallClock: Sendable {
  /// `now` is the present date and time of day.
  ///
  /// `ClockTime`. Can jump in both directions, because the user can set the clock of the Mac.
  var now: ClockTime { get }
}
