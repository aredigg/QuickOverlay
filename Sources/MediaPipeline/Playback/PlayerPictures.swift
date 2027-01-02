// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreMedia
public import Foundation
import MovieContainer
import OverlayFoundation
public import OverlayRendering
import Synchronization

/// `PlayerPictures` hands out the pictures of a recording while it is played.
///
/// ## Purpose
///
/// The player belongs to the thread of the interface. Drawing must not wait for that thread, so it
/// gets this, which any thread can use.
///
/// The picture that is seen stays until a newer one is due. So nothing flickers when the film is
/// stopped, or while the player is on its way to another picture.
public final class PlayerPictures: Sendable {
  /// `Picture` is a picture that was handed out.
  ///
  /// `Result<ShownPicture, RenderingError>`. An error if the app cannot draw it.
  private typealias Picture = Result<ShownPicture, RenderingError>

  /// `Seen` is what all screens have seen so far.
  ///
  /// ## Purpose
  ///
  /// Knows if the picture tells where the player is. After a jump, the old picture is still seen
  /// for a while. It can also be one on the way, if the player was sent to several pictures at
  /// once.
  private final class Seen: Sendable {
    /// `State` is what changes.
    ///
    /// ## Purpose
    ///
    /// All of it must fit together at any time.
    struct State {
      /// `picture` is the newest picture that any screen has taken.
      ///
      /// `Picture?`. `nil` before the first one.
      var picture: Picture?

      /// `order` is how many pictures have come before this one.
      ///
      /// `Int`. -1 before the first one. A screen that lags behind has an older picture.
      var order = -1

      /// `isPlayed` tells if the picture has come while the film was played, after the last jump.
      ///
      /// `Bool`. `false` for the picture of a jump.
      var isPlayed = false

      /// `target` is the picture to which the player was sent last.
      ///
      /// `Int`. Its place in the list of all pictures.
      var target = 0

      /// `place` is the picture where the player is, as far as this can be seen.
      ///
      /// `Int?`. Its place in the list of all pictures. `nil` if nothing was seen since the last
      /// jump.
      var place: Int? {
        guard let number = try? picture?.get().number, isPlayed || number == target else {
          return nil
        }
        return number
      }
    }

    /// `state` is what was seen.
    ///
    /// `Mutex<State>`. It is never held for longer than some millionths of a second.
    let state = Mutex(State())
  }

  /// `receiver` has the pictures that this screen has not seen yet.
  ///
  /// `PictureReceiver`. It gets the pictures of this recording, and no others.
  private let receiver: PictureReceiver

  /// `times` tells when each picture appears.
  ///
  /// `PictureTimes`. In the whole recording.
  private let times: PictureTimes

  /// `framings` tells how the pictures of each file are shown.
  ///
  /// `[(end: Int, framing: PictureFraming)]`. As in ``PlayableRecording``.
  private let framings: [(end: Int, framing: PictureFraming)]

  /// `seen` is what was seen so far.
  ///
  /// `Seen`. The same for all screens that show this recording.
  private let seen: Seen

  /// `viewer` stands for the screen.
  ///
  /// `Int`. The receiver keeps the pictures for it.
  private let viewer: Int

  /// `own` is what was handed out to this screen last.
  ///
  /// `Mutex<Picture?>`. `nil` before the first one. Only used while `seen` is held.
  private let own = Mutex<Picture?>(nil)

  /// `place` is the picture that was handed out last, if it tells where the player is.
  ///
  /// `Int?`. Its place in the list of all pictures. `nil` as long as the picture from before the
  /// last jump is seen.
  var place: Int? { seen.state.withLock { $0.place } }

  /// `bell` rings whenever a picture has come.
  ///
  /// `Bell`. Then it is worth asking for a picture. Only the thread of this screen waits for it.
  let bell: Bell

  /// `isMoreComing` tells if a picture waits until it is due.
  ///
  /// `Bool`. If not, nothing changes until the bell rings.
  var isMoreComing: Bool { receiver.isMoreComing(for: viewer) }

  /// `init(of:from:)` connects a recording with the player.
  ///
  /// - Parameters:
  ///   - recording: `PlayableRecording`. The recording.
  ///   - receiver: `PictureReceiver`. Gets its pictures.
  init(of recording: PlayableRecording, from receiver: PictureReceiver) {
    self.receiver = receiver
    times = recording.times
    framings = recording.framings
    seen = Seen()
    (viewer, bell) = receiver.enter()
  }

  /// `init(beside:)` connects another screen with the same player.
  ///
  /// - Parameter other: `PlayerPictures`. Those of the first screen.
  private init(beside other: PlayerPictures) {
    (receiver, times, framings) = (other.receiver, other.times, other.framings)
    seen = other.seen
    (viewer, bell) = receiver.enter()
  }

  /// `deinit` forgets the screen.
  deinit { receiver.leave(viewer) }

  /// `forAnotherScreen()` lets a second screen show the same recording.
  ///
  /// Each screen gets every picture at its own time, although two displays are never in step. No
  /// picture is decoded or copied twice. At first, the new screen has the picture that is seen on
  /// the other one.
  ///
  /// - Returns: `PlayerPictures`. Only for this screen. When it is gone, nothing is kept for it.
  public func forAnotherScreen() -> PlayerPictures { PlayerPictures(beside: self) }

  /// `hold(at:within:)` lets nothing else be seen than now, until the player goes to its target.
  ///
  /// - Parameters:
  ///   - moment: `VideoTime`. Where the clock of the player is.
  ///   - distance: `Duration`. How far away the picture that is seen can be. If it is further away,
  ///     nobody has looked for a while.
  /// - Returns: `Int`. The place of the picture that is seen in the list of all pictures. If nobody
  ///   has looked, it is the one that belongs to the moment. But the clock also goes on if the disk
  ///   does not answer. So it is never further away from the target than the picture that has come
  ///   last, and it is the target itself if none has come.
  func hold(at moment: VideoTime, within distance: Duration) -> Int {
    seen.state.withLock { seen in
      let newest = receiver.hold()
      if let number = seen.place, times[number].lowerBound <= moment.advanced(by: distance),
        moment <= times[number].upperBound.advanced(by: distance)
      {
        return number
      }
      let number = times.index(at: moment)
      let way = min(number, seen.target)...max(number, seen.target)
      return min(max(newest ?? seen.target, way.lowerBound), way.upperBound)
    }
  }

  /// `expect(_:)` tells where the player goes.
  ///
  /// From now on, other pictures do not tell where it is, until it plays again.
  ///
  /// - Parameter number: `Int`. The picture, as a place in the list of all pictures.
  func expect(_ number: Int) {
    seen.state.withLock {
      $0.target = number
      $0.isPlayed = false
    }
  }

  /// `picture(at:every:)` returns the picture that shall be seen at a moment.
  ///
  /// After a stop or a jump, the old picture is returned until the new one is ready.
  ///
  /// While a film is played, each picture is seen if the screen is fast enough, even if macOS has
  /// not asked for one in time. Then the next ones are late for a moment.
  ///
  /// - Parameters:
  ///   - moment: `TimeInterval`. When the picture will be on the screen, in seconds on the clock of
  ///     the screen. A little ahead of now.
  ///   - interval: `TimeInterval?`. How many seconds there are between two pictures of the screen.
  ///     `nil` if nobody knows. Then pictures that are late are lost.
  /// - Returns: `ShownPicture?`. `nil` if the first picture is not ready yet.
  /// - Throws: `RenderingError`. If the picture cannot be drawn. This stays so until another one is
  ///   due.
  public func picture(
    at moment: TimeInterval, every interval: TimeInterval? = nil
  ) throws(RenderingError) -> ShownPicture? {
    try seen.state.withLock { seen throws(RenderingError) in
      let time = CMTime(seconds: moment, preferredTimescale: CMTime.precision)
      if let (number, order, isPlayed, picture) = receiver.take(
        for: viewer, at: time, every: interval)
      {
        let framing = framings.first { number < $0.end }?.framing ?? .whole
        let shown = Result { () throws(RenderingError) in
          ShownPicture(
            number: number, time: times.starts[number],
            picture: try VideoPicture(picture, framing: framing))
        }
        own.withLock { $0 = shown }
        if order > seen.order {
          (seen.picture, seen.order, seen.isPlayed) = (shown, order, isPlayed)
        }
      }
      return try (own.withLock { $0 } ?? seen.picture)?.get()
    }
  }
}
