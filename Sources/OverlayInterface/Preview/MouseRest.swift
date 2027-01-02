// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Observation

/// `MouseRest` tells when the mouse has not been moved for a while.
///
/// ## Purpose
///
/// While a video is watched, nothing shall cover it. What can be clicked only comes when the user
/// reaches for the mouse.
@Observable @MainActor final class MouseRest {
  /// `length` is how long the mouse has to lie still.
  ///
  /// `Duration`. About as long as in other players.
  static let length = Duration.seconds(2)

  /// `isOver` tells if the rest is over, because the user is moving the mouse.
  ///
  /// `Bool`. `false` at first, and again some time after the last movement.
  private(set) var isOver = false

  /// `isNeeded` tells if the mouse is on something that can be clicked.
  ///
  /// `Bool`. Then it may lie still for as long as the user likes.
  var isNeeded = false { didSet { if isNeeded != oldValue { move() } } }

  /// `clock` measures the time.
  ///
  /// `any Clock<Duration>`. Tests have their own.
  private let clock: any Clock<Duration>

  /// `wait` ends when the mouse has lain still for long enough.
  ///
  /// `Task<Void, Never>?`. `nil` before the first movement.
  @ObservationIgnored private var wait: Task<Void, Never>?

  /// `init(clock:)` starts with a mouse that lies still.
  ///
  /// - Parameter clock: `any Clock<Duration>`. Measures the time.
  init(clock: any Clock<Duration> = .continuous) { self.clock = clock }

  /// `deinit` stops waiting.
  isolated deinit { wait?.cancel() }

  /// `move()` is called whenever the mouse is moved.
  func move() {
    wait?.cancel()
    if !isOver { isOver = true }
    guard !isNeeded else { return }
    wait = Task { [weak self, clock] in
      try? await clock.sleep(for: Self.length)
      if !Task.isCancelled { self?.isOver = false }
    }
  }

  /// `leave()` is called when the mouse is somewhere else.
  func leave() {
    isNeeded = false
    wait?.cancel()
    isOver = false
  }
}
