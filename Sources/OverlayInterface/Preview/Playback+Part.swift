// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MediaPipeline
import MovieContainer
import OverlayFoundation
import OverlayModel

/// What the user wants to have of the recording is marked at the picture that is seen.
extension Playback {
  /// `markStart()` lets the part begin with the picture that is seen.
  ///
  /// At the first picture of the recording, the mark is removed.
  public func markStart() {
    let first = visibleTimes?.starts.first
    preview.mark(.markStart) { $0.begin(at: time == first ? nil : time) }
  }

  /// `markEnd()` lets the part end with the picture that is seen.
  ///
  /// At the last picture of the recording, the mark is removed.
  public func markEnd() {
    let last = visibleTimes?.starts.last
    preview.mark(.markEnd) { $0.end(at: time == last ? nil : time) }
  }

  /// `clearMarks()` chooses the whole recording again.
  public func clearMarks() { preview.mark(.clearMarks) { $0 = ChosenPart() } }

  /// `canMark` tells if a picture is seen that can be marked.
  ///
  /// `Bool`. `false` while a recording is being opened.
  public var canMark: Bool { !preview.isOpening && preview.visible != nil }

  /// `canClearMarks` tells if something is marked.
  ///
  /// `Bool`. `false` if the whole recording is wanted.
  public var canClearMarks: Bool { canMark && !preview.part.isWhole }

  /// `visibleTimes` tells when each picture appears.
  ///
  /// `PictureTimes?`. `nil` if no recording is seen.
  var visibleTimes: PictureTimes? { preview.visible?.player.times }

  /// `visiblePart` is the part of the recording that is seen.
  ///
  /// `ChosenPart`. All of it if nothing is marked.
  var visiblePart: ChosenPart { preview.part }
}
