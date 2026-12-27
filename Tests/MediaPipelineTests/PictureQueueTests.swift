// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreMedia
import Testing

@testable import MediaPipeline

/// `PictureQueueTests` guards that every picture is seen at its time, and only once.
@Suite struct PictureQueueTests {
  /// `Picture` stands for a decoded picture.
  ///
  /// ## Purpose
  ///
  /// The tests can find out if it still needs memory.
  private final class Picture {}

  /// `second(_:_:)` is a moment on the clock of the player.
  ///
  /// - Parameters:
  ///   - number: `Int64`. How many seconds have passed since the film was started.
  ///   - direction: `FloatingPointSign`. How it is played.
  /// - Returns: `CMTime`. The film is started after a hundred seconds.
  private func second(_ number: Int64, _ direction: FloatingPointSign) -> CMTime {
    CMTime(value: direction == .plus ? 100 + number : 100 - number, timescale: 1)
  }

  /// `everyPictureIsSeenAtItsTime(direction:)` fails if a picture is seen too early or too late, or
  /// if it comes back.
  ///
  /// If nobody has looked for a while, only the newest one is seen. If a film gets slower, somebody
  /// can ask for an earlier moment than before.
  ///
  /// - Parameter direction: `FloatingPointSign`. How the film is played.
  @Test(arguments: [FloatingPointSign.plus, .minus])
  func everyPictureIsSeenAtItsTime(direction: FloatingPointSign) {
    var queue = PictureQueue<Int>()
    for number in 1...5 {
      let time = second(10 * Int64(number), direction)
      queue.add(number, for: time, direction: direction, now: second(0, direction))
    }
    let looks: [(second: Int64, picture: Int?)] = [
      (9, nil), (10, 1), (10, nil), (19, nil), (21, 2), (18, nil), (45, 4), (39, nil), (50, 5),
      (99, nil),
    ]
    for look in looks {
      #expect(queue.take(at: second(look.second, direction)) == look.picture, "\(look.second)")
    }
  }

  /// `aJumpIsSeenAtOnce(direction:)` fails if the picture of a jump waits for the clock, or if it
  /// hides the pictures after it.
  ///
  /// The clock can still be anywhere when this picture comes.
  ///
  /// - Parameter direction: `FloatingPointSign`. How the film is played after the jump.
  @Test(arguments: [FloatingPointSign.plus, .minus])
  func aJumpIsSeenAtOnce(direction: FloatingPointSign) {
    for now in [second(-50, direction), second(50, direction)] {
      var queue = PictureQueue<Int>()
      queue.add(1, for: second(0, direction), direction: nil, now: now)
      queue.add(2, for: second(60, direction), direction: direction, now: now)
      #expect(queue.take(at: now) == 1)
      #expect(queue.take(at: now) == nil)
      #expect(queue.take(at: second(60, direction)) == 2)
    }
  }

  /// `overtakenPicturesAreForgotten()` fails if pictures pile up while nobody looks at a film.
  ///
  /// It can be played in a window that is not visible. Every picture of a 4K video needs 12 MB.
  /// Here, each one comes a second before it is due.
  @Test func overtakenPicturesAreForgotten() {
    var queue = PictureQueue<Picture>()
    weak var overtaken: Picture?
    weak var current: Picture?
    do {
      let pictures = [Picture(), Picture(), Picture()]
      (overtaken, current) = (pictures[0], pictures[1])
      for (number, picture) in pictures.enumerated() {
        let (time, now) = (second(Int64(number), .plus), second(Int64(number) - 1, .plus))
        queue.add(picture, for: time, direction: .plus, now: now)
      }
    }
    #expect(overtaken == nil)
    #expect(current != nil)
    #expect(queue.take(at: second(1, .plus)) === current)
  }
}
