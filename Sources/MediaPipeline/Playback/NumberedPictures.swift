// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import MovieContainer
import OverlayFoundation

/// `NumberedPictures` tells ``PictureReceiver`` which pictures a recording has.
///
/// ## Purpose
///
/// AVFoundation creates the object that receives the pictures, so nothing can be given to it when
/// it is made. But it gets this together with every picture.
final class NumberedPictures: NSObject, AVVideoCompositionInstructionProtocol, Sendable {
  /// `track` holds the pictures.
  ///
  /// `CMPersistentTrackID`. Its number in the sequence of all files.
  let track: CMPersistentTrackID

  /// `times` tells when each picture appears.
  ///
  /// `PictureTimes`. In the whole recording.
  private let times: PictureTimes

  /// `detours` are moments to which the player only goes to get rid of old pictures.
  ///
  /// `[CMTime]`. Nobody shall see what is handed over for them.
  let detours: [CMTime]

  /// `timeRange` tells how long this is valid.
  ///
  /// `CMTimeRange`. Without an end, because the pictures can be a little shorter than the sound.
  let timeRange = CMTimeRange(start: .zero, duration: .positiveInfinity)

  /// `enablePostProcessing` tells if something else is drawn onto the pictures afterwards.
  ///
  /// `Bool`. Never.
  let enablePostProcessing = false

  /// `containsTweening` tells if the same picture could look different at another time.
  ///
  /// `Bool`. Never.
  let containsTweening = false

  /// `passthroughTrackID` would let the player leave out ``PictureReceiver``.
  ///
  /// `CMPersistentTrackID`. No track, because every picture needs its number.
  let passthroughTrackID = kCMPersistentTrackID_Invalid

  /// `requiredSourceTrackIDs` are the tracks that are needed.
  ///
  /// `[NSValue]?`. Only the one with the pictures.
  var requiredSourceTrackIDs: [NSValue]? { [NSNumber(value: track)] }

  /// `init(_:in:)` describes a recording.
  ///
  /// - Parameters:
  ///   - times: `PictureTimes`. When each picture appears.
  ///   - track: `CMPersistentTrackID`. Where the pictures are.
  init(_ times: PictureTimes, in track: CMPersistentTrackID) {
    self.times = times
    self.track = track
    detours = times.detours
  }

  /// `number(at:isBackwards:)` finds out which picture the player hands over.
  ///
  /// Forwards, the time is when the picture appears. Backwards, it is when the picture disappears,
  /// and this is when the next one appears. After a jump, or if the direction has changed, it can
  /// be any moment between the two. macOS and this app can round differently by a billionth of a
  /// second.
  ///
  /// - Parameters:
  ///   - time: `CMTime`. The time that the player states.
  ///   - isBackwards: `Bool`. Whether the player goes backwards.
  /// - Returns: `Int`. The place of the picture in the list of all pictures.
  func number(at time: CMTime, isBackwards: Bool) -> Int {
    let moment = VideoTime(time) ?? times.end
    return times.index(at: moment.advanced(by: .nanoseconds(isBackwards ? -10 : 10)))
  }

  /// `start(of:isBackwards:)` tells from when on a picture shall be seen.
  ///
  /// If the video pauses, the picture before is seen meanwhile. Backwards, it starts where the pause
  /// ends. But the player asks for it only where the pause begins.
  ///
  /// - Parameters:
  ///   - number: `Int`. The place of the picture in the list of all pictures.
  ///   - isBackwards: `Bool`. Whether the player goes backwards.
  /// - Returns: `CMTime`. When the clock of the player reaches the picture.
  func start(of number: Int, isBackwards: Bool) -> CMTime {
    let picture = times[number]
    return CMTime(isBackwards ? picture.upperBound : picture.lowerBound)
  }
}
