// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreMedia

/// `PictureQueue` keeps pictures until they shall be seen.
///
/// ## Purpose
///
/// macOS decodes pictures before they are needed. It has a queue for them itself. But after a jump,
/// this one now and then sticks to an old picture, although the right one has come. Here, every
/// picture that has come can also be seen.
///
/// A picture that was taken never comes back. The moment that is asked for lies a little ahead. So
/// when a film gets slower, the picture before would otherwise be seen again.
///
/// The type parameter `Picture` is what waits. The queue does not need to know more about it.
struct PictureQueue<Picture> {
  /// `Entry` is a picture that waits.
  ///
  /// ## Purpose
  ///
  /// Knows when the picture is due.
  private struct Entry {
    /// `picture` is what waits.
    ///
    /// `Picture`. It can be large.
    let picture: Picture

    /// `time` is when the picture appears.
    ///
    /// `CMTime`. On the clock of the player.
    let time: CMTime

    /// `direction` tells how the film is played.
    ///
    /// `FloatingPointSign?`. `nil` for the picture of a jump.
    let direction: FloatingPointSign?

    /// `isDue(at:)` tells if the picture shall be seen.
    ///
    /// The picture of a jump is always due, because the clock can still be somewhere else.
    ///
    /// - Parameter moment: `CMTime`. Where the clock is.
    /// - Returns: `Bool`. `true` if the clock has reached its time.
    func isDue(at moment: CMTime) -> Bool {
      switch direction {
      case .plus?: time <= moment
      case .minus?: time >= moment
      case nil: true
      }
    }
  }

  /// `entries` are the pictures that wait.
  ///
  /// `[Entry]`. In the order in which they are seen. Usually not more than ten.
  private var entries: [Entry] = []

  /// `isEmpty` tells if no picture waits.
  ///
  /// `Bool`. It does not matter whether one is due already.
  var isEmpty: Bool { entries.isEmpty }

  /// `newest(at:)` finds the picture that shall be seen.
  ///
  /// - Parameter moment: `CMTime`. Where the clock of the player is.
  /// - Returns: `Int?`. Its place in `entries`. `nil` if no picture is due.
  private func newest(at moment: CMTime) -> Int? {
    entries.prefix { $0.isDue(at: moment) }.indices.last
  }

  /// `add(_:for:direction:now:)` lets a picture wait.
  ///
  /// If nobody looks, the pictures that are overtaken are forgotten. Otherwise they would soon fill
  /// the memory.
  ///
  /// - Parameters:
  ///   - picture: `Picture`. It is seen after all that wait already.
  ///   - time: `CMTime`. When it appears. If the film is played backwards, this is when it ends.
  ///   - direction: `FloatingPointSign?`. How the film is played. `nil` for the picture of a jump.
  ///   - now: `CMTime?`. Where the clock of the player is. `nil` if it does not exist yet.
  mutating func add(
    _ picture: Picture, for time: CMTime, direction: FloatingPointSign?, now: CMTime?
  ) {
    entries.append(Entry(picture: picture, time: time, direction: direction))
    if let now, let newest = newest(at: now) { entries.removeFirst(newest) }
  }

  /// `take(at:)` takes the picture that shall be seen, and forgets all before it.
  ///
  /// - Parameter moment: `CMTime`. Where the clock of the player is.
  /// - Returns: `Picture?`. `nil` if there is no other one than before.
  mutating func take(at moment: CMTime) -> Picture? {
    guard let newest = newest(at: moment) else { return nil }
    defer { entries.removeFirst(newest + 1) }
    return entries[newest].picture
  }
}
