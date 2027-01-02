// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MediaPipeline
import MovieContainer
public import Observation
import OverlayFoundation
import OverlayModel

/// `Playback` plays the recording that is seen in the window.
///
/// ## Purpose
///
/// The menu bar, the keys, and the buttons below the video offer the same commands. Here it is
/// decided what each of them does, so that all of them agree.
///
/// While a recording is being opened, this remembers what the user wants. So nobody has to wait for
/// a slow disk before pressing a key.
@Observable @MainActor public final class Playback {
  /// `speeds` are the speeds that can be chosen.
  ///
  /// `[Double]`. The slowest one first. 1 is as fast as it was recorded.
  public static let speeds = [0.25, 0.5, 1, 2, 4]

  /// `chosenSpeed` is how fast a recording is played normally.
  ///
  /// `Double`. One of `speeds`. It stays the same for all recordings of the window.
  public private(set) var chosenSpeed = 1.0

  /// `preview` has the recording.
  ///
  /// `ProjectPreview`. It also tells if one is being opened.
  let preview: ProjectPreview

  /// `interruptedSpeed` is how fast the recording was played before it was interrupted last.
  ///
  /// `Double`. 0 if it stood still.
  private var interruptedSpeed = 0.0

  /// `isLooping` tells if the marked part is played again and again.
  ///
  /// `Bool`. If nothing is marked, this is the whole recording.
  public var isLooping = false { didSet { followLoop() } }

  /// `loopSpeed` is how fast the user wants the recording to be played.
  ///
  /// `Double?`. `nil` after the user has stopped it. So it only starts again if it came to its end.
  @ObservationIgnored private var loopSpeed: Double? { didSet { loopClip = preview.clip } }

  /// `loopClip` stands for the recording that has this speed.
  ///
  /// `ProjectClip.ID?`. Another recording never starts by itself.
  @ObservationIgnored private var loopClip: ProjectClip.ID?

  /// `loop` goes back to the start of the part each time.
  ///
  /// `Task<Void, Never>?`. `nil` if this is not wanted.
  @ObservationIgnored private var loop: Task<Void, Never>?

  /// `deinit` ends the loop.
  isolated deinit { loop?.cancel() }

  /// `init(of:)` creates the commands for a window.
  ///
  /// - Parameter preview: `ProjectPreview`. Has the recording.
  init(of preview: ProjectPreview) {
    self.preview = preview
  }

  /// `player` is where the commands go.
  ///
  /// `PreviewPlayer?`. `nil` if there is none, or if the next recording is being opened.
  private var player: PreviewPlayer? { preview.isOpening ? nil : preview.visible?.player }

  /// `telemetry` tells how far the measurements of the camera are.
  ///
  /// `TelemetryReading?`. Those of the recording that is seen. `nil` if there is none.
  var telemetry: TelemetryReading? { preview.visible?.telemetry }

  /// `isPossible` tells whether there is something to play.
  ///
  /// `Bool`. `true` also while a recording is being opened.
  public var isPossible: Bool { preview.isOpening || preview.visible != nil }

  /// `speed` tells how fast the recording is played.
  ///
  /// `Double`. 0 if it stands still. Negative numbers go backwards. If it is being opened, this is
  /// what will happen afterwards.
  var speed: Double { player?.speed ?? preview.speedAfterOpening ?? 0 }

  /// `isPlaying` tells whether the recording is played.
  ///
  /// `Bool`. `true` also if it is played backwards.
  public var isPlaying: Bool { speed != 0 }

  /// `name(of:)` writes a speed for the user.
  ///
  /// - Parameter speed: `Double`. The speed.
  /// - Returns: `String`. Such as "0.5×", with the decimal separator of the user's region.
  public static func name(of speed: Double) -> String { speed.formatted() + "×" }

  /// `toggle()` plays the recording at the chosen speed, or stops it.
  public func toggle() {
    if isPlaying { stop() } else { play(at: chosenSpeed) }
  }

  /// `stop()` stops at the picture that is seen.
  public func stop() {
    loopSpeed = nil
    preview.speedAfterOpening = nil
    player?.stop()
  }

  /// `playForwards()` plays the recording, and gets faster each time.
  ///
  /// It starts at the chosen speed. If the recording is played forwards already, it gets twice as
  /// fast, but not faster than the fastest speed that can be chosen.
  public func playForwards() { play(towards: 1) }

  /// `playBackwards()` plays the recording backwards, and gets faster each time.
  ///
  /// This is the same as `playForwards()` in the other direction.
  public func playBackwards() { play(towards: -1) }

  /// `play(towards:)` plays the recording in one direction, and gets faster each time.
  ///
  /// - Parameter direction: `Double`. 1 for forwards, and -1 for backwards.
  private func play(towards direction: Double) {
    let present = speed * direction
    play(at: direction * (present > 0 ? min(present * 2, Self.speeds.max() ?? 1) : chosenSpeed))
  }

  /// `play(at:)` plays the recording, as soon as it is open.
  ///
  /// - Parameter speed: `Double`. How fast, but not 0. Negative numbers go backwards.
  func play(at speed: Double) {
    loopSpeed = speed
    if let player { player.play(at: speed) } else { preview.speedAfterOpening = speed }
  }

  /// `changeSpeed(to:)` chooses how fast a recording is played normally.
  ///
  /// If it is played already, it goes on at this speed, in the same direction.
  ///
  /// - Parameter speed: `Double`. One of `speeds`.
  public func changeSpeed(to speed: Double) {
    chosenSpeed = speed
    if isPlaying { play(at: self.speed < 0 ? -speed : speed) }
  }

  /// `step(by:)` stops, and goes on by some pictures.
  ///
  /// - Parameter count: `Int`. How many pictures. Negative numbers go back.
  public func step(by count: Int) {
    loopSpeed = nil
    player?.step(by: count)
  }

  /// `goToStart()` goes to the first picture.
  ///
  /// If the recording is played, it goes on from there.
  public func goToStart() { player?.go(to: 0) }

  /// `goToEnd()` goes to the last picture, and stops there.
  public func goToEnd() {
    stop()
    player?.go(to: .max)
  }

  /// `go(to:)` goes to the picture that is seen at a moment.
  ///
  /// - Parameter moment: `VideoTime`. In the whole recording.
  func go(to moment: VideoTime) {
    if let player { player.go(to: player.times.index(at: moment)) }
  }

  /// `followLoop()` starts or ends the loop.
  private func followLoop() {
    loop?.cancel()
    loop = nil
    if !isPlaying { loopSpeed = nil }
    guard isLooping else { return }
    let changes = Observations { [weak self] in
      [self?.time.nanoseconds ?? 0, self?.isPlaying == true ? 1 : 0]
    }
    loop = Task { [weak self] in
      for await _ in changes { self?.goRound() }
    }
  }

  /// `goRound()` goes back to the start if the part is over.
  ///
  /// If the recording is played backwards, it goes to the end instead. A part with a single picture
  /// just stays there. So does a recording that stands still, unless it came to its own end.
  private func goRound() {
    guard let player, let loopSpeed, loopClip == preview.clip else { return }
    let (times, part) = (player.times, preview.part)
    let first = part.first.map(times.index) ?? 0
    let last = part.last.map(times.index) ?? times.starts.count - 1
    let number = times.index(at: time)
    let isOver = loopSpeed > 0 ? number >= last : number <= first
    guard isPlaying || number == (loopSpeed > 0 ? times.starts.count - 1 : 0) else { return }
    guard first < last, isOver || !(first...last).contains(number) else { return }
    player.go(to: loopSpeed > 0 ? first : last)
    if player.speed == 0 { player.play(at: loopSpeed) }
  }

  /// `interrupt(_:)` stops the recording for a while.
  ///
  /// It goes on at the same speed afterwards, unless it has come to its end meanwhile.
  ///
  /// - Parameter isStart: `Bool`. `true` when the user takes hold of the slider, and `false` when
  ///   the user lets go.
  func interrupt(_ isStart: Bool) {
    if isStart {
      interruptedSpeed = speed
      stop()
    } else {
      let end = interruptedSpeed < 0 ? 0 : (player?.times.starts.count ?? 1) - 1
      if interruptedSpeed != 0, player?.target != end { play(at: interruptedSpeed) }
    }
  }

  /// `time` is when the picture appears that is seen.
  ///
  /// `VideoTime`. In the whole recording. If the recording is on its way to another picture, this
  /// is the time of that one. The start if there is no recording.
  var time: VideoTime { preview.visible?.time ?? VideoTime(nanoseconds: 0) }

  /// `readableTime` is the time for which numbers are written beside the video.
  ///
  /// `VideoTime`. That of the picture, but while a video is played, it only changes four times in a
  /// second. Nobody could read more, and every change is work.
  var readableTime: VideoTime {
    let step: Int64 = isPlaying ? 250_000_000 : 1
    return VideoTime(nanoseconds: time.nanoseconds / step * step)
  }

  /// `place(on:)` is where the knob of a slider belongs.
  ///
  /// While the recording is played, this changes in steps that can be seen. Moving the knob is more
  /// work for the Mac than drawing the time beside it.
  ///
  /// - Parameter width: `Double`. How long the slider is, in points.
  /// - Returns: `VideoTime`. Not more than one point before `time`. The same as `time` if the
  ///   recording stands still.
  func place(on width: Double) -> VideoTime {
    place(inStepsOf: Double(lastTime.nanoseconds) / max(1, width))
  }

  /// `place(inStepsOf:)` is where something belongs that moves with the recording.
  ///
  /// - Parameter step: `Double`. How much time the smallest step is that can be seen, in
  ///   nanoseconds.
  /// - Returns: `VideoTime`. Not more than one step before `time`. The same as `time` if the
  ///   recording stands still.
  func place(inStepsOf step: Double) -> VideoTime {
    let step = isPlaying ? max(1, Int64(step)) : 1
    return VideoTime(nanoseconds: time.nanoseconds / step * step)
  }

  /// `lastTime` is when the last picture appears.
  ///
  /// `VideoTime`. The largest value of `time`.
  var lastTime: VideoTime { preview.visible?.player.times.starts.last ?? VideoTime(nanoseconds: 0) }

  /// `end` is when the recording is over.
  ///
  /// `VideoTime`. The length of the recording.
  var end: VideoTime { preview.visible?.player.times.end ?? VideoTime(nanoseconds: 0) }

  /// `isLong` tells whether times need hours.
  ///
  /// `Bool`. `true` if the recording lasts for an hour or more.
  var isLong: Bool { end.nanoseconds >= 3_600_000_000_000 }
}
