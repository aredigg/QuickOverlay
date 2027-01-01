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

  /// `Show` is a film on a screen.
  ///
  /// ## Purpose
  ///
  /// Tells which pictures are seen if the screen does not ask as regularly as it should.
  private struct Show {
    /// `numbers` are the pictures that were seen.
    ///
    /// `[Int]`. In this order.
    private(set) var numbers: [Int] = []

    /// `delay` is how late the last picture was.
    ///
    /// `Double`. In seconds.
    private(set) var delay = 0.0

    /// `init(rate:speed:direction:refreshes:interval:)` shows a film that is longer than the screen
    /// asks for it.
    ///
    /// - Parameters:
    ///   - rate: `Double`. How many pictures the film has in a second.
    ///   - speed: `Double`. How fast it is played.
    ///   - direction: `FloatingPointSign`. In which direction.
    ///   - refreshes: `[Double]`. When the screen asks, in seconds.
    ///   - interval: `Double`. How often it normally asks.
    init(
      rate: Double, speed: Double = 1, direction: FloatingPointSign = .plus, refreshes: [Double],
      interval: Double
    ) {
      let sign: Double = direction == .plus ? 1 : -1
      func clock(_ seconds: Double) -> CMTime {
        CMTime(seconds: 100 + sign * seconds, preferredTimescale: 1_000_000)
      }
      var queue = PictureQueue<Int>()
      let count = Int((refreshes.last ?? 0) * speed * rate) + 5
      for number in 0..<count {
        queue.add(number, for: clock(Double(number) / rate), direction: direction, now: nil)
      }
      for moment in refreshes {
        let pace = PicturePace(speed: speed, interval: interval)
        guard let number = queue.take(at: clock(moment * speed), pace: pace) else { continue }
        numbers.append(number)
        delay = moment - Double(number) / rate / speed
      }
    }
  }

  /// `aMissedRefreshLosesNothing(rate:direction:)` fails if a picture is never seen because macOS
  /// has not asked for it in time, or if the film is late for ever afterwards.
  ///
  /// This happened in every second trial with a video in 4K.
  ///
  /// - Parameters:
  ///   - rate: `Double`. How many pictures the film has in a second.
  ///   - direction: `FloatingPointSign`. How it is played.
  @Test(arguments: [24, 50, 59.94, 60], [FloatingPointSign.plus, .minus])
  func aMissedRefreshLosesNothing(rate: Double, direction: FloatingPointSign) {
    let refreshes = (0..<300).filter { ![40, 90, 91, 200].contains($0) }.map { Double($0) / 72 }
    let show = Show(rate: rate, direction: direction, refreshes: refreshes, interval: 1 / 72)
    #expect(show.numbers == Array(0..<show.numbers.count) && show.numbers.count > 90)
    #expect(show.delay < 1 / 72)
  }

  /// `anUnevenScreenLosesNothing(rate:)` fails if a film that has as many pictures in a second as
  /// the screen loses some of them, because macOS states the times of the screen not quite exactly.
  ///
  /// Once, a picture is asked for too late. From then on, two of them are always due.
  ///
  /// - Parameter rate: `Double`. How many pictures the film has in a second.
  @Test(arguments: [59.94, 60]) func anUnevenScreenLosesNothing(rate: Double) {
    let turns = (0..<600).filter { $0 != 100 }
    let refreshes = turns.map { Double($0) / 60 + ($0 % 3 == 0 ? 0.0005 : -0.0005) }
    let show = Show(rate: rate, refreshes: refreshes, interval: 1 / 60)
    #expect(show.numbers == Array(0..<show.numbers.count) && show.numbers.count > 590)
  }

  /// `aFastFilmIsOnTime(speed:)` fails if a film that has more pictures than the screen can show
  /// falls behind, or if it does not go on evenly.
  ///
  /// - Parameter speed: `Double`. How fast it is played.
  @Test(arguments: [1.5, 2, 4]) func aFastFilmIsOnTime(speed: Double) {
    let refreshes = (0..<300).map { Double($0) / 72 }
    let show = Show(rate: 60, speed: speed, refreshes: refreshes, interval: 1 / 72)
    let steps = zip(show.numbers, show.numbers.dropFirst()).map { $1 - $0 }
    #expect(show.delay < 1 / 60 && (steps.max() ?? 9) - (steps.min() ?? 0) == 1)
  }

  /// `aLongHangIsSkipped()` fails if the film is behind its sound after the Mac has hung.
  @Test func aLongHangIsSkipped() {
    let refreshes = (0..<300).filter { !(100..<130).contains($0) }.map { Double($0) / 72 }
    let show = Show(rate: 60, refreshes: refreshes, interval: 1 / 72)
    let steps = zip(show.numbers, show.numbers.dropFirst()).map { $1 - $0 }.filter { $0 > 1 }
    #expect(steps.count == 1 && steps[0] > 20 && show.delay < 1 / 72)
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

  /// `aJumpMakesOldPicturesWorthless()` fails if a picture from before a jump is seen after it,
  /// only because it would still have been in time.
  @Test func aJumpMakesOldPicturesWorthless() {
    func clock(_ milliseconds: Int64) -> CMTime { CMTime(value: milliseconds, timescale: 1000) }
    let pace = PicturePace(speed: 1, interval: 1 / 72)
    var queue = PictureQueue<Int>()
    for (number, time) in [0, 17, 10, 27].enumerated() {
      queue.add(number, for: clock(Int64(time)), direction: number == 2 ? nil : .plus, now: nil)
    }
    #expect(queue.take(at: clock(30), pace: pace) == 2)
    #expect(queue.take(at: clock(30), pace: pace) == 3)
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
