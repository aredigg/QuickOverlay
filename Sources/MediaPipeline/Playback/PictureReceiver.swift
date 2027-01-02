// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import OverlayRendering
import Synchronization

/// `PictureReceiver` receives every picture that macOS has decoded, and keeps it until it is due.
///
/// ## Purpose
///
/// Values and gauges must fit the picture that is seen, not the one before or after it. Apple's
/// player states a time for each picture. But when it plays backwards, this is the end of the
/// picture. Only here it is known which one is meant, because the player tells the direction before
/// it hands over a picture.
///
/// AVFoundation creates this object, because an app can put its own effects between the decoder and
/// the screen. There are no effects here. The pictures only wait in a ``PictureQueue``, together
/// with their numbers, and the drawing takes them from there. If several screens show the
/// recording, each has a queue of its own, because they do not look at the same moments.
///
/// Now and then, macOS hands over an old picture after a jump, or none at all.
/// ``PictureRecognition`` notices this, and ``PreviewPlayer`` jumps again.
final class PictureReceiver: NSObject, AVVideoCompositing {
  /// `NumberedPicture` is a picture that is known.
  ///
  /// `(number: Int, order: Int, isPlayed: Bool, picture: CVReadOnlyPixelBuffer)`. Its place in the
  /// ``MovieContainer/PictureTimes`` of the recording, how many pictures have come before it,
  /// whether it has come while the film was played, not after a jump, and what is seen.
  typealias NumberedPicture = (
    number: Int, order: Int, isPlayed: Bool, picture: CVReadOnlyPixelBuffer
  )

  /// `Viewer` is a screen that shows the recording.
  ///
  /// ## Purpose
  ///
  /// A picture that one screen has taken still waits for the others.
  private struct Viewer {
    /// `queue` holds the pictures that this screen has not taken yet.
    ///
    /// `PictureQueue<NumberedPicture>`. Empty after every stop.
    var queue = PictureQueue<NumberedPicture>()

    /// `bell` rings whenever a picture has come.
    ///
    /// `Bell`. Only one thread can wait for it.
    let bell = Bell()
  }

  /// `State` is what must be remembered from one picture to the next.
  ///
  /// ## Purpose
  ///
  /// The player can use several threads, and the drawing uses another one.
  private struct State {
    /// `item` is the recording in the player.
    ///
    /// `AVPlayerItem?`. It has the clock that tells when a picture is due. `nil` before the
    /// recording is opened. The item keeps this object, so this must not keep the item.
    weak var item: AVPlayerItem?

    /// `recognition` finds out which picture was handed over.
    ///
    /// `PictureRecognition`. It remembers what the player does.
    var recognition = PictureRecognition()

    /// `viewers` are the screens.
    ///
    /// `[Int: Viewer]`. Each has a number. Usually, there is only one.
    var viewers: [Int: Viewer] = [:]

    /// `viewerCount` is how many screens there have been so far.
    ///
    /// `Int`. The number of the next one.
    var viewerCount = 0

    /// `pictureCount` is how many pictures have come so far.
    ///
    /// `Int`. Tells which of two pictures is the newer one.
    var pictureCount = 0

    /// `newest` is the picture that has come last.
    ///
    /// `Int?`. Its place in the list of all pictures. `nil` if none has come since the player went
    /// to its target.
    var newest: Int?

    /// `last` is the picture that macOS has got back last.
    ///
    /// `CVReadOnlyPixelBuffer?`. `nil` before the first one.
    var last: CVReadOnlyPixelBuffer?
  }

  /// `wishes` tells the player how the pictures must be stored.
  ///
  /// `[String: any Sendable]`. In a way that can be drawn.
  private static let wishes = CVPixelBufferAttributes(
    pixelFormatTypes: VideoPicture.formats, compatibility: .metalTexture
  ).rawAttributes

  /// `sourcePixelBufferAttributes` tells how pictures must be stored when they come in.
  ///
  /// `[String: any Sendable]?`. Never `nil`.
  let sourcePixelBufferAttributes: [String: any Sendable]? = wishes

  /// `requiredPixelBufferAttributesForRenderContext` tells how new pictures must be stored.
  ///
  /// `[String: any Sendable]`. The same.
  let requiredPixelBufferAttributesForRenderContext = wishes

  /// `canConformColorOfSourceFrames` keeps the player from changing colors.
  ///
  /// `Bool`. The drawing engine does that.
  let canConformColorOfSourceFrames = true

  /// `supportsWideColorSourceFrames` tells the player that it may hand over any color.
  ///
  /// `Bool`. The drawing engine knows all of them.
  let supportsWideColorSourceFrames = true

  /// `supportsHDRSourceFrames` lets the player turn HDR video into ordinary video.
  ///
  /// `Bool`. The drawing engine cannot show it yet.
  let supportsHDRSourceFrames = false

  /// `missed` tells for which moments no picture was handed over.
  ///
  /// `AsyncStream<CMTime>`. The moments, exactly as they were asked for. It ends when the recording
  /// is closed.
  let missed: AsyncStream<CMTime>

  /// `report` fills `missed`.
  ///
  /// `AsyncStream<CMTime>.Continuation`. Only the newest one is kept, because no other jump counts.
  private let report: AsyncStream<CMTime>.Continuation

  /// `state` holds what must be remembered.
  ///
  /// `Mutex<State>`. Only one thread can use it at a time.
  private let state = Mutex(State())

  /// `newest` is the picture that has come last.
  ///
  /// `Int?`. Its place in the list of all pictures. `nil` if none has come since the player went to
  /// its target. It can be due much later.
  var newest: Int? { state.withLock { $0.newest } }

  /// `init()` is called by AVFoundation when a recording is opened.
  override init() {
    (missed, report) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    super.init()
  }

  /// `deinit` tells whoever waits for missed pictures that there will be no more.
  deinit { report.finish() }

  /// `follow(_:)` tells which clock counts.
  ///
  /// - Parameter item: `AVPlayerItem`. The one for which AVFoundation has created this object.
  func follow(_ item: AVPlayerItem) {
    state.withLock { $0.item = item }
  }

  /// `enter()` lets another screen show the recording.
  ///
  /// - Returns: `(viewer: Int, bell: Bell)`. The number of the screen, and what rings whenever a
  ///   picture has come for it. The picture can be due much later.
  func enter() -> (viewer: Int, bell: Bell) {
    state.withLock { state in
      let (number, viewer) = (state.viewerCount, Viewer())
      state.viewers[number] = viewer
      state.viewerCount += 1
      return (number, viewer.bell)
    }
  }

  /// `leave(_:)` forgets a screen.
  ///
  /// - Parameter viewer: `Int`. The number of the screen.
  func leave(_ viewer: Int) {
    _ = state.withLock { $0.viewers.removeValue(forKey: viewer) }
  }

  /// `isMoreComing(for:)` tells if a picture waits until it is due.
  ///
  /// - Parameter viewer: `Int`. The number of the screen.
  /// - Returns: `Bool`. Also `true` if it is due, but this screen has not taken it yet.
  func isMoreComing(for viewer: Int) -> Bool {
    state.withLock { $0.viewers[viewer]?.queue.isEmpty == false }
  }

  /// `hold()` forgets all pictures, and accepts no others until `release()` is called.
  ///
  /// The player calls this when it stops.
  ///
  /// - Returns: `Int?`. The picture that has come last, as in `newest`.
  func hold() -> Int? {
    state.withLock { state in
      state.recognition.hold()
      for viewer in state.viewers.keys { state.viewers[viewer]?.queue = PictureQueue() }
      return state.newest
    }
  }

  /// `release()` lets the next pictures count.
  ///
  /// The player calls this before it goes to its target. Whatever has come before does not tell any
  /// more where it is.
  func release() {
    state.withLock { state in
      state.recognition.release()
      state.newest = nil
    }
  }

  /// `take(for:at:every:)` takes the picture that shall be seen at a moment.
  ///
  /// - Parameters:
  ///   - viewer: `Int`. The number of the screen.
  ///   - moment: `CMTime`. On the clock of the screen.
  ///   - interval: `Double?`. How many seconds there are between two pictures of the screen. `nil`
  ///     if nobody knows. Then pictures that are late are lost.
  /// - Returns: `NumberedPicture?`. `nil` if there is no other one than before.
  func take(
    for viewer: Int, at moment: CMTime, every interval: Double? = nil
  ) -> NumberedPicture? {
    state.withLock { state in
      guard let clock = state.item?.timebase else { return nil }
      return state.viewers[viewer]?.queue.take(
        at: CMClock.hostTimeClock.convertTime(moment, to: clock),
        pace: interval.map { PicturePace(speed: clock.rate, interval: $0) })
    }
  }

  /// `renderContextChanged(_:)` is told about new settings.
  ///
  /// They do not change anything here.
  ///
  /// - Parameter newRenderContext: `AVVideoCompositionRenderContext`. The new settings.
  func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

  /// `anticipateRendering(using:)` is told what the player will ask for next.
  ///
  /// The player calls this before each picture.
  ///
  /// - Parameter renderHint: `AVVideoCompositionRenderHint`. From which time to which. The end is
  ///   earlier than the start if the player goes backwards, and the same after a jump.
  func anticipateRendering(using renderHint: AVVideoCompositionRenderHint) {
    let (start, end) = (renderHint.startCompositionTime, renderHint.endCompositionTime)
    state.withLock {
      $0.recognition.direction = start == end ? nil : start < end ? .plus : .minus
    }
  }

  /// `startRequest(_:)` lets a picture wait until it is due.
  ///
  /// macOS always gets a picture back, although nobody ever sees it. With an error, it would stop
  /// asking.
  ///
  /// - Parameter request: `AVAsynchronousVideoCompositionRequest`. The picture and its time. There
  ///   is none if the video pauses, or if it is damaged. This also happens where two files meet,
  ///   because their times are rounded. It always comes with ``NumberedPictures``.
  func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
    guard let recording = request.videoCompositionInstruction as? NumberedPictures else {
      return request.finishCancelledRequest()
    }
    let time = request.compositionTime
    let picture = request.sourceReadOnlyPixelBuffer(byTrackID: recording.track)
    let own = picture.map { $0.movieTime ?? time }
    let bells = state.withLock { state -> [Bell]? in
      guard let number = state.recognition.number(at: time, for: own, in: recording), let picture
      else { return nil }
      let direction = state.recognition.direction
      let start = recording.start(of: number, isBackwards: direction == .minus)
      let now = state.item?.timebase?.time
      for viewer in state.viewers.keys {
        state.viewers[viewer]?.queue.add(
          (number, state.pictureCount, direction != nil, picture), for: start,
          direction: direction, now: now)
      }
      state.pictureCount += 1
      state.newest = number
      return state.viewers.values.map(\.bell)
    }
    if let bells { for bell in bells { bell.ring() } } else { report.yield(time) }
    do {
      request.finish(withComposedPixelBuffer: try answer(picture, in: request.renderContext))
    } catch {
      request.finish(with: error)
    }
  }

  /// `answer(_:in:)` chooses what macOS gets back.
  ///
  /// - Parameters:
  ///   - picture: `CVReadOnlyPixelBuffer?`. What macOS has handed over.
  ///   - context: `AVVideoCompositionRenderContext`. Can make new pictures.
  /// - Returns: `CVReadOnlyPixelBuffer`. The same picture. If there is none, the last one, or an
  ///   empty one before the first.
  /// - Throws: `any Error`. If there is no memory for the empty one.
  private func answer(
    _ picture: CVReadOnlyPixelBuffer?, in context: AVVideoCompositionRenderContext
  ) throws -> CVReadOnlyPixelBuffer {
    try state.withLock { state in
      let answer =
        try picture ?? state.last ?? CVReadOnlyPixelBuffer(context.makeMutablePixelBuffer())
      state.last = answer
      return answer
    }
  }
}
