// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreMedia

/// `PictureRecognition` finds out which picture macOS has handed over, and if it counts.
///
/// ## Purpose
///
/// Now and then, macOS hands over an old picture after a jump, or none at all. But every picture
/// knows for which moment it was decoded, so this is noticed.
///
/// A stop needs more care. macOS can still ask for a picture from before, even after it has said
/// that the next jump is finished. And a picture that was decoded backwards only knows its end,
/// which is also the start of the next picture. So an old one could be taken for its neighbor.
///
/// Therefore nothing counts after a stop until the first picture of the recording has come. No
/// other picture ends there, and everything older has come before it. ``PreviewPlayer`` only goes
/// there for this reason, so this picture is never the right one.
struct PictureRecognition {
  /// `mostDoubts` is how many pictures do not count on the way to the target.
  ///
  /// `Int`. Usually, the first picture of the recording ends this much earlier. But it can be
  /// damaged, and then it never comes.
  private static let mostDoubts = 3

  /// `direction` tells how the film is played.
  ///
  /// `FloatingPointSign?`. `nil` for a jump.
  var direction: FloatingPointSign?

  /// `isHeld` tells if the player has stopped, and is not on its way to its target yet.
  ///
  /// `Bool`. Nothing counts then.
  private var isHeld = false

  /// `doubts` is how many pictures do not count, even if they look right.
  ///
  /// `Int`. 0 if nothing old can come any more.
  private var doubts = 0

  /// `hold()` is called when the player stops.
  mutating func hold() {
    isHeld = true
    doubts = Self.mostDoubts
  }

  /// `release()` is called before the player goes to its target.
  mutating func release() {
    isHeld = false
  }

  /// `number(at:for:in:)` finds out which picture this is.
  ///
  /// Forwards, a picture is decoded for its start, and the player can ask for it a little later.
  /// Backwards, it is decoded for exactly the moment that the player asks for. Only before a pause,
  /// the two can differ a little. This is still the right picture if its own moment is not at the
  /// same time the end of one picture and the start of the next.
  ///
  /// - Parameters:
  ///   - time: `CMTime`. The moment for which the player asks.
  ///   - own: `CMTime?`. The moment for which the picture was decoded. `nil` if macOS hands over
  ///     nothing.
  ///   - recording: `NumberedPictures`. All pictures.
  /// - Returns: `Int?`. Its place in the list of all pictures. `nil` if there is no picture, if it
  ///   is certainly or possibly another one, or if nobody shall see it.
  mutating func number(
    at time: CMTime, for own: CMTime?, in recording: NumberedPictures
  ) -> Int? {
    let isBackwards = direction == .minus
    let number = recording.number(at: time, isBackwards: isBackwards)
    let isRight =
      own.map { own in
        let isStarted = recording.number(at: own, isBackwards: false) == number
        let isEnded = recording.number(at: own, isBackwards: true) == number
        return isBackwards ? own == time || isStarted && isEnded : isStarted
      } ?? false
    if recording.detours.contains(time) {
      if isRight, number == 0 { doubts = 0 }
      return nil
    }
    guard !isHeld, doubts == 0 else {
      if !isHeld { doubts -= 1 }
      return nil
    }
    return isRight ? number : nil
  }
}
