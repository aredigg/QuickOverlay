// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
public import MovieContainer
public import Observation
public import OverlayFoundation
import Telemetry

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
///
/// If a disk rests or is gone, the player of macOS does not tell. Its clock just goes on without
/// pictures. So this looks from time to time if they still come, and asks the disk if they do not.
/// If it does not answer, the recording waits for it, and nothing is lost. If something cannot be
/// read, it is known why.
@Observable @MainActor public final class PreviewPlayer {
  /// `isObservable` lets the interface follow what the player does.
  ///
  /// `Void`. This must happen once, before the first player of the app is created.
  private static let isObservable: Void = { AVPlayer.isObservationEnabled = true }()

  /// `patience` is how often the same jump is repeated.
  ///
  /// `Int`. Once is nearly always enough. A damaged picture never comes.
  private static let patience = 5

  /// `rhythm` tells how often this looks if the pictures still come.
  ///
  /// `Duration`. Rarely enough that it costs nothing.
  private static let rhythm = Duration.milliseconds(250)

  /// `supplyLength` is how much is read in advance.
  ///
  /// `Duration`. As long as the user would need to see it. With a single second, some starts from a
  /// hard disk were as slow as before.
  private static let supplyLength = Duration.seconds(3)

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

  /// `recording` knows where each picture is stored.
  ///
  /// `JoinedVideo`. Only used if a picture stays away.
  private let recording: JoinedVideo

  /// `pace` tells when it is time to look again.
  ///
  /// `any Clock<Duration>`. The clock of the Mac.
  private let pace: any Clock<Duration>

  /// `isWatching` tells that this looks from time to time if the pictures come.
  ///
  /// `Bool`. `false` if none is expected.
  private var isWatching = false

  /// `latest` is what had come last when this looked the last time.
  ///
  /// `Int??`. A place in the list of all pictures, or `nil` if there was none. `nil` also if nobody
  /// has looked since the last command.
  private var latest: Int??

  /// `inquiry` asks the disk why no picture comes.
  ///
  /// `DiskInquiry?`. `nil` as long as all is well.
  private var inquiry: DiskInquiry?

  /// `supply` reads in advance what is needed first when the recording is played.
  ///
  /// `DiskInquiry?`. `nil` as soon as this is done, or if the player goes somewhere else.
  private var supply: DiskInquiry?

  /// `storage` knows where the pictures are on the disk.
  ///
  /// `Task<PictureStorage, Never>?`. `nil` until the recording is played fast or backwards.
  private var storage: Task<PictureStorage, Never>?

  /// `readAhead` reads the next pictures before the player needs them.
  ///
  /// `ReadAhead?`. Only while the recording is played fast or backwards.
  private(set) var readAhead: ReadAhead?

  /// `isOver` tells that the clock of the player has come to the end of the recording.
  ///
  /// `Bool`. If the last picture is missing, the recording only ends when it is known that this is
  /// not the fault of the disk.
  private var isOver = false

  /// `isWaiting` tells that the disk does not answer.
  ///
  /// `Bool`. The picture that is seen stays until it does. Then the recording goes on from there,
  /// as fast as before.
  public private(set) var isWaiting = false

  /// `problem` tells why the next picture cannot be read.
  ///
  /// `FileError?`. The recording stands still then. `nil` if nothing is wrong, and as soon as it is
  /// told to do something else, because other pictures may still be there.
  public private(set) var problem: FileError?

  /// `speed` tells how fast the recording is played.
  ///
  /// `Double`. 1 is as fast as it was recorded. 0 stands still. Negative numbers go backwards.
  public var speed: Double { nextSpeed ?? Double(player.rate) }

  /// `needsDisk` tells if the next pictures must come from the disk soon.
  ///
  /// `Bool`. `false` if the recording stands still, and nothing is missing to play it.
  public var needsDisk: Bool { speed != 0 || isJumping || isWaiting || supply != nil }

  /// `clock` is where the player is.
  ///
  /// `VideoTime`. The picture that was drawn last can be a little ahead of it.
  private var clock: VideoTime { VideoTime(player.currentTime()) ?? times.end }

  /// `init(_:readyFor:pace:)` opens a recording, and stands still at its first picture.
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
  ///   - pace: `some Clock<Duration>`. Tells when to look if the pictures still come.
  /// - Throws: `PlaybackError`. If macOS cannot play it.
  public init(
    _ recording: PlayableRecording, readyFor speed: Double? = nil,
    pace: some Clock<Duration> = .continuous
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
    self.recording = recording.recording
    self.pace = pace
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
    watch()
  }

  /// `play(at:)` starts to play from the picture that is seen.
  ///
  /// If it stands still at the last one, the recording starts again from its beginning. If a jump
  /// is not finished yet, or if the disk does not answer, this waits for it.
  ///
  /// - Parameter speed: `Double`. How fast, but not 0. Negative numbers go backwards.
  public func play(at speed: Double) {
    (endSpeed, problem) = (nil, nil)
    if direction != nil, direction != speed.sign { stop() }
    let isOver = self.speed == 0 && target == times.starts.count - 1
    if isOver, speed > 0 { jump(to: 0) }
    guard !isJumping, !isWaiting else {
      nextSpeed = speed
      return
    }
    nextSpeed = nil
    direction = speed.sign
    detours = Array(times.detours.suffix(1))
    display = display ?? AwakeDisplay(for: "playback")
    player.rate = Float(speed)
    watch()
  }

  /// `stop()` stands still at the picture that is seen.
  ///
  /// A picture is chosen for the moment when it will be on the screen, so it can be a little ahead
  /// of the player's clock. The player goes to exactly this picture. If nobody looks at the
  /// pictures, it stays where its clock is, but not behind the last picture that has come.
  public func stop() {
    (nextSpeed, endSpeed) = (nil, nil)
    if direction != nil { jump(to: hold()) } else if !isJumping { display = nil }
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

  /// `lastNumber` is the picture with which the recording ends.
  ///
  /// `Int`. Its place in the list of all pictures. It is the first one if it is played backwards.
  private var lastNumber: Int { direction == .minus ? 0 : times.starts.count - 1 }

  /// `arriveAtTheEnd()` is called when the clock of the player has come to the end.
  ///
  /// The last picture has come long before that, unless something is wrong. So this looks at once.
  /// Nothing happens if the player has been sent somewhere else meanwhile.
  private func arriveAtTheEnd() {
    guard direction != nil, times.index(at: clock) == lastNumber else { return }
    isOver = true
    _ = look()
  }

  /// `finish()` stops at the last picture, because the recording has ended.
  private func finish() {
    let (end, speed) = (lastNumber, speed)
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
    (target, endSpeed, repetitions, readAhead) = (number, nil, 0, nil)
    (inquiry, supply, isOver, isWaiting, problem) = (nil, nil, false, false, nil)
    jump()
    watch()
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
      goOn()
    }
  }

  /// `goOn()` does what had to wait for a jump, or for the disk.
  private func goOn() {
    guard !isJumping else { return }
    if let nextSpeed { play(at: nextSpeed) } else { display = nil }
  }

  /// `watch()` looks from time to time if the pictures come, until none is expected any more.
  private func watch() {
    latest = nil
    guard !isWatching else { return }
    isWatching = true
    Task { [weak self, pace] in
      repeat { try? await pace.sleep(for: Self.rhythm) } while self?.look() == true
      self?.isWatching = false
      self?.prepare()
    }
  }

  /// `prepare()` reads what is needed first when the recording is played.
  ///
  /// The player of macOS only begins with that when it is played, and a slow disk then needs a
  /// second or more. macOS keeps for a while what was read once, no matter by whom. So this does
  /// not have to keep anything itself. If something cannot be read, this is only a problem if the
  /// recording is really played.
  private func prepare() {
    guard direction == nil else { return }
    let start = times.starts[target]
    supply = DiskInquiry(for: start..<start.advanced(by: Self.supplyLength), of: recording) {
      [weak self] _ in self?.supply = nil
    }
  }

  /// `look()` notices if a picture is due that has not come, and asks the disk for it.
  ///
  /// The disk is only asked if nothing at all has come since the last look. If it has not answered
  /// when this looks once more, the recording waits for it. If it delivers everything, the picture
  /// stays away for another reason, and the player is left alone.
  ///
  /// The recording ends in the same way. If its last picture is missing, this waits for the answer
  /// first.
  ///
  /// - Returns: `Bool`. `false` if no other picture is expected.
  private func look() -> Bool {
    guard problem == nil else { return false }
    keepAhead()
    guard !isWaiting || nextSpeed == nil else { return true }
    let newest = receiver.newest
    let isSilent = latest == .some(newest)
    latest = .some(newest)
    let due = direction == nil ? target : times.index(at: clock)
    let isLate = isLate(newest, for: due)
    guard isLate, isSilent else {
      inquiry = nil
      if isWaiting {
        isWaiting = false
        goOn()
      } else if isOver, !isLate {
        finish()
      }
      return isLate || direction != nil
    }
    let moment = times.starts[due]
    if let inquiry, inquiry.period.contains(moment) {
      if !inquiry.isAnswered { wait() } else if isOver { finish() }
      return isWaiting || direction != nil
    }
    inquiry = DiskInquiry(for: period(around: moment), of: recording) { [weak self] problem in
      self?.use(problem)
    }
    return true
  }

  /// `keepAhead()` reads in advance if the player is too slow to do this itself.
  ///
  /// At normal speed, it can. This begins a little after the player, so that both do not need the
  /// disk at the same time when the recording starts to move.
  private func keepAhead() {
    guard let direction, direction == .minus || speed > 1 else {
      readAhead = nil
      return
    }
    let storage = storage ?? Task { [recording] in await PictureStorage(of: recording) }
    let readAhead = readAhead ?? ReadAhead(from: storage, isBackwards: direction == .minus)
    (self.storage, self.readAhead) = (storage, readAhead)
    let (clock, distance) = (clock, Self.supplyLength * speed)
    let limit = clock.advanced(by: distance)
    readAhead.follow(min(clock, limit)..<max(clock, limit))
  }

  /// `isLate(_:for:)` tells whether a picture is missing.
  ///
  /// - Parameters:
  ///   - newest: `Int?`. The picture that has come last, as a place in the list of all pictures.
  ///   - due: `Int`. The one that should be seen now.
  /// - Returns: `Bool`. `true` if this one has not come yet.
  private func isLate(_ newest: Int?, for due: Int) -> Bool {
    guard let newest else { return true }
    return switch direction {
    case .plus?: newest < due
    case .minus?: newest > due
    case nil: newest != due
    }
  }

  /// `period(around:)` chooses the pictures for which the disk is asked.
  ///
  /// These are the next ones that the player needs. Before it can show a single picture, it needs
  /// some of those before it. It is the same if it plays backwards.
  ///
  /// - Parameter moment: `VideoTime`. When the picture appears that has not come.
  /// - Returns: `Range<VideoTime>`. Longer if the recording is played faster.
  private func period(around moment: VideoTime) -> Range<VideoTime> {
    let second = Duration.seconds(1) * max(1, abs(speed))
    let (before, after) = direction == .plus ? (second / 2, second) : (second * 2, second / 2)
    return moment.advanced(by: .zero - before)..<moment.advanced(by: after)
  }

  /// `wait()` keeps the picture that is seen until the disk answers.
  private func wait() {
    if direction != nil {
      let (speed, inquiry) = (speed, inquiry)
      jump(to: hold())
      (nextSpeed, self.inquiry) = (speed, inquiry)
    }
    isWaiting = true
  }

  /// `use(_:)` does what the answer of the disk allows.
  ///
  /// - Parameter problem: `FileError?`. Why a picture cannot be read. `nil` if all is well.
  private func use(_ problem: FileError?) {
    if let problem {
      stop()
      (inquiry, isWaiting, self.problem) = (nil, false, problem)
    } else if isWaiting {
      isWaiting = false
      goOn()
    }
  }
}
