// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
public import MovieContainer
public import Observation
import OverlayFoundation

/// `PreviewPlayer` plays a recording.
///
/// ## Purpose
///
/// Apple's player reads the files, decodes the pictures, and keeps the time in step with the sound.
/// This adds what an overlay needs: it is known which picture is seen, a pause keeps exactly this
/// one, and a jump always arrives at exactly the right one.
///
/// The player of macOS 27.3 makes mistakes if it jumps after it was played. It can stay at the old
/// picture, hand over another one that it has decoded before, or stop showing pictures at all. So
/// every jump takes the same safe way. The player stands still, turns forwards, and goes to the
/// first picture of the recording. Only then it goes to the picture that is wanted.
/// ``PictureRecognition`` follows this, and notices if macOS still hands over a wrong picture. Then
/// the jump is repeated.
///
/// If the recording has ended, the player goes to its last picture in the same way. macOS could
/// stop there by itself. But then it also stops a few recordings that have just been started again.
///
/// Nothing of this is seen, because ``PlayerPictures`` keeps the old picture until the right one is
/// there. Only one jump runs at a time. Whatever is asked for meanwhile happens afterwards. If one
/// jump interrupted another, macOS would now and then show neither of the two pictures.
@Observable @MainActor public final class PreviewPlayer {
  /// `isObservable` lets the interface follow what the player does.
  ///
  /// `Void`. This must happen once, before the first player of the app is created.
  private static let isObservable: Void = { AVPlayer.isObservationEnabled = true }()

  /// `patience` is how often the same jump is repeated.
  ///
  /// `Int`. Once is nearly always enough. A damaged picture never comes.
  private static let patience = 5

  /// `pictures` hands out the pictures that shall be seen.
  ///
  /// `PlayerPictures`. Any thread can use it.
  public let pictures: PlayerPictures

  /// `times` tells when each picture appears.
  ///
  /// `PictureTimes`. In the whole recording.
  public let times: PictureTimes

  /// `player` does the work.
  ///
  /// `AVPlayer`. It never plays another recording.
  private let player: AVPlayer

  /// `receiver` gets every picture.
  ///
  /// `PictureReceiver`. It must know when the player stops, and when it goes to its target.
  private let receiver: PictureReceiver

  /// `ending` connects the player with the message that the recording has ended.
  ///
  /// `NotificationCenter.ObservationToken?`. macOS tells it only as long as this exists.
  private var ending: NotificationCenter.ObservationToken?

  /// `direction` tells how the player has moved since its last jump.
  ///
  /// `FloatingPointSign?`. `nil` if it has not moved. Also `nil` during a jump.
  private var direction: FloatingPointSign?

  /// `detours` lists where the player must go before it can go to its target.
  ///
  /// `[CMTime]`. Empty if it has not moved since its last jump.
  private var detours: [CMTime] = []

  /// `target` is the picture where the player shall stand.
  ///
  /// `Int`. Its place in the list of all pictures. Another one can be seen for a moment, or for
  /// longer if this one is damaged. While the recording is played, this is where it was started.
  public private(set) var target = 0

  /// `isSent` tells if the player is on its way to this picture, or already there.
  ///
  /// `Bool`. `false` if it must jump.
  private var isSent = true

  /// `isJumping` tells if a jump is not finished yet.
  ///
  /// `Bool`. Including the detours.
  private var isJumping = false

  /// `moment` is the time to which the player was sent last.
  ///
  /// `CMTime`. A little after the start of a picture.
  private var moment = CMTime.zero

  /// `repetitions` tells how often the jump to this picture was repeated.
  ///
  /// `Int`. Not more often than `patience`.
  private var repetitions = 0

  /// `display` keeps the display awake while the recording is played.
  ///
  /// `AwakeDisplay?`. `nil` as soon as it stands still, and the last jump is finished. If another
  /// recording goes on at once, the display does not go dark in between.
  private var display: AwakeDisplay?

  /// `nextSpeed` is how fast the recording is played after the jump.
  ///
  /// `Double?`. `nil` if it stands still then, or if there is no jump.
  private var nextSpeed: Double?

  /// `endSpeed` is how fast the recording was played when it came to its end by itself.
  ///
  /// `Double?`. Negative if it was played backwards to its beginning. `nil` before that, and as
  /// soon as it is told to do something else.
  public private(set) var endSpeed: Double?

  /// `speed` tells how fast the recording is played.
  ///
  /// `Double`. 1 is as fast as it was recorded. 0 stands still. Negative numbers go backwards.
  public var speed: Double { nextSpeed ?? Double(player.rate) }

  /// `clock` is where the player is.
  ///
  /// `VideoTime`. The picture that was drawn last can be a little ahead of it.
  private var clock: VideoTime { VideoTime(player.currentTime()) ?? times.end }

  /// `init(_:readyFor:)` opens a recording, and stands still at its first picture.
  ///
  /// macOS only decodes pictures if it has somewhere to put them. So the player gets a video
  /// output, but nobody ever asks this one for a picture.
  ///
  /// If the recording will be played soon, macOS decodes the next pictures already now. Otherwise,
  /// it only begins with that when the recording is played, and needs up to a tenth of a second.
  /// This is not offered later. If it happened during a jump, in rare cases no picture would ever
  /// come again.
  ///
  /// - Parameters:
  ///   - recording: `PlayableRecording`. The recording.
  ///   - speed: `Double?`. How fast it will be played soon. `nil` if nobody knows whether it will.
  /// - Throws: `PlaybackError`. If macOS cannot play it.
  public init(
    _ recording: PlayableRecording, readyFor speed: Double? = nil
  ) async throws(PlaybackError) {
    Self.isObservable
    let item = AVPlayerItem(asset: recording.sequence)
    item.videoComposition = recording.delivery
    guard let receiver = item.customVideoCompositor as? PictureReceiver else {
      throw .refused(code: AVError.Code.unknown.rawValue)
    }
    receiver.follow(item)
    player = AVPlayer(playerItem: item)
    player.actionAtItemEnd = .none
    player.videoOutput = AVPlayerVideoOutput(
      specification: AVVideoOutputSpecification(tagCollections: [.monoscopicForVideoOutput()]))
    pictures = PlayerPictures(of: recording, from: receiver)
    times = recording.times
    self.receiver = receiver
    Task { [weak self, missed = receiver.missed] in
      for await moment in missed { self?.repeatJump(to: moment) }
    }
    ending = NotificationCenter.default.addObserver(of: item, for: RecordingEnded.self) {
      [weak self] _ in await self?.arriveAtTheEnd()
    }
    await item.whenPrepared()
    if let error = item.error { throw PlaybackError(error) }
    if let speed, player.status == .readyToPlay {
      player.preroll(atRate: Float(speed), completionHandler: nil)
    }
  }

  /// `play(at:)` starts to play from the picture that is seen.
  ///
  /// If it stands still at the last one, the recording starts again from its beginning. If a jump
  /// is not finished yet, this waits for it.
  ///
  /// - Parameter speed: `Double`. How fast, but not 0. Negative numbers go backwards.
  public func play(at speed: Double) {
    endSpeed = nil
    if direction != nil, direction != speed.sign { stop() }
    let isOver = self.speed == 0 && target == times.starts.count - 1
    if isOver, speed > 0 { jump(to: 0) }
    guard !isJumping else {
      nextSpeed = speed
      return
    }
    nextSpeed = nil
    direction = speed.sign
    detours = Array(times.detours.suffix(1))
    display = display ?? AwakeDisplay(for: "playback")
    player.rate = Float(speed)
  }

  /// `stop()` stands still at the picture that is seen.
  ///
  /// A picture is chosen for the moment when it will be on the screen, so it can be a little ahead
  /// of the player's clock. The player goes to exactly this picture. If nobody looks at the
  /// pictures, it stays where its clock is.
  public func stop() {
    (nextSpeed, endSpeed) = (nil, nil)
    if direction != nil { jump(to: hold()) }
  }

  /// `go(to:)` jumps to a picture.
  ///
  /// The old picture is seen until this one is ready. If the recording is played, it goes on from
  /// there.
  ///
  /// - Parameter number: `Int`. Its place in the list of all pictures. The first or the last one is
  ///   shown if there is none.
  public func go(to number: Int) {
    if direction != nil {
      nextSpeed = speed
      _ = hold()
    }
    jump(to: min(max(number, 0), times.starts.count - 1))
  }

  /// `step(by:)` stops, and goes on by some pictures.
  ///
  /// This counts from the picture where the player shall stand, not from the one that is seen. So
  /// no step is lost if the next one follows quickly, and nobody gets stuck at a damaged picture.
  ///
  /// - Parameter count: `Int`. How many pictures. Negative numbers go back.
  public func step(by count: Int) {
    stop()
    go(to: target + count)
  }

  /// `arriveAtTheEnd()` stops at the last picture when the recording has ended.
  ///
  /// If it was played backwards, this is the first one. macOS sometimes leaves it out. Nothing
  /// happens if the player has been sent somewhere else meanwhile.
  private func arriveAtTheEnd() {
    let end = direction == .minus ? 0 : times.starts.count - 1
    guard direction != nil, times.index(at: clock) == end else { return }
    let speed = speed
    _ = hold()
    jump(to: end)
    endSpeed = speed
  }

  /// `hold()` stands still, and lets nothing else be seen than now.
  ///
  /// - Returns: `Int`. The picture that is seen, as a place in the list of all pictures.
  private func hold() -> Int {
    defer { player.rate = 0 }
    return pictures.hold(at: clock, within: .seconds(1) * max(1, abs(speed)))
  }

  /// `jump(to:)` changes the target, and sends the player there.
  ///
  /// - Parameter number: `Int`. The picture. It must exist.
  private func jump(to number: Int) {
    pictures.expect(number)
    (target, endSpeed, repetitions) = (number, nil, 0)
    jump()
  }

  /// `repeatJump(to:)` repeats a jump after which macOS has not handed over the right picture.
  ///
  /// This time, it goes over the second picture too. If the player was stopped within the first one
  /// after it went backwards, macOS hands over nothing until it has been somewhere else.
  ///
  /// If the recording is already played again, the next pictures come by themselves.
  ///
  /// - Parameter moment: `CMTime`. The time for which the right picture did not come.
  private func repeatJump(to moment: CMTime) {
    guard isSent, moment == self.moment, direction == nil, repetitions < Self.patience else {
      return
    }
    repetitions += 1
    detours = times.detours
    jump()
  }

  /// `place(in:)` chooses the time to which the player jumps.
  ///
  /// It is a little after the start of the picture. If the film is played backwards from there, the
  /// next picture must not come at once. macOS then asks for it at a time that does not fit.
  ///
  /// - Parameter picture: `Range<VideoTime>`. When the picture is seen.
  /// - Returns: `CMTime`. Two thousandths of a second after its start, but not after its middle.
  private static func place(in picture: Range<VideoTime>) -> CMTime {
    let half = picture.lowerBound.duration(to: picture.upperBound) / 2
    return CMTime(picture.lowerBound.advanced(by: min(half, .milliseconds(2))))
  }

  /// `jump()` sends the player to its target, unless it is still on its way to another one.
  ///
  /// macOS does nothing if the player already is where it shall go. This would be wrong if the
  /// picture has come before, but was refused. So the player then goes a tiny bit further.
  private func jump() {
    isSent = false
    guard !isJumping else { return }
    isJumping = true
    Task.immediate {
      while !isSent {
        if direction == .minus { for rate in [1, 0] as [Float] { player.rate = rate } }
        direction = nil
        isSent = detours.isEmpty
        if isSent {
          receiver.release()
          let place = Self.place(in: times[target])
          moment = place == moment ? place + .microsecond : place
        } else {
          moment = detours.removeFirst()
        }
        await player.seek(to: moment, toleranceBefore: .zero, toleranceAfter: .zero)
      }
      isJumping = false
      if let nextSpeed { play(at: nextSpeed) } else { display = nil }
    }
  }
}
