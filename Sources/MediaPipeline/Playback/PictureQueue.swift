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

  /// `next(before:at:pace:)` finds the picture that shall be seen, if none shall be lost.
  ///
  /// What waits since before a jump does not count any more.
  ///
  /// - Parameters:
  ///   - newest: `Int`. The place of the newest picture that is due.
  ///   - moment: `CMTime`. Where the clock of the player is.
  ///   - pace: `PicturePace`. How quickly pictures are needed.
  /// - Returns: `Int`. The place of the oldest one that is not too late. The newest one if the
  ///   screen is too slow to show all of them.
  private func next(before newest: Int, at moment: CMTime, pace: PicturePace) -> Int {
    let jump = entries[...newest].lastIndex { $0.direction == nil } ?? 0
    guard
      let first = entries[jump...newest].firstIndex(where: {
        CMTimeAbsoluteValue($0.time - moment) <= pace.delay
      }), first < newest,
      CMTimeAbsoluteValue(entries[first + 1].time - entries[first].time) >= pace.step
    else { return newest }
    return first
  }

  /// `take(at:pace:)` takes the picture that shall be seen, and forgets all before it.
  ///
  /// - Parameters:
  ///   - moment: `CMTime`. Where the clock of the player is.
  ///   - pace: `PicturePace?`. How quickly pictures are needed. `nil` if only the newest one
  ///     counts.
  /// - Returns: `Picture?`. `nil` if there is no other one than before.
  mutating func take(at moment: CMTime, pace: PicturePace? = nil) -> Picture? {
    guard let newest = newest(at: moment) else { return nil }
    let number = pace.map { next(before: newest, at: moment, pace: $0) } ?? newest
    defer { entries.removeFirst(number + 1) }
    return entries[number].picture
  }
}
