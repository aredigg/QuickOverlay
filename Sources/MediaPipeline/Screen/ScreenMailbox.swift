// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import OverlayRendering
import Synchronization

/// `ScreenMailbox` connects the interface with the drawing thread.
///
/// ## Purpose
///
/// Only the newest wish counts. If the interface changes something many times in a row, the drawing
/// thread does not have to catch up with all of it.
final class ScreenMailbox: Sendable {
  /// `Letter` tells what the drawing thread shall do.
  ///
  /// ## Purpose
  ///
  /// Everything in it was true at the same moment.
  struct Letter: Sendable {
    /// `overlay` tells what is drawn onto the video.
    ///
    /// `(any Overlay)?`. `nil` for nothing.
    fileprivate(set) var overlay: (any Overlay)?

    /// `version` tells how often the overlay, or what is behind it, was changed.
    ///
    /// `Int`. If it is the same as before, the picture does not have to be drawn again.
    fileprivate(set) var version = 0

    /// `isVideoHidden` tells if the overlay is seen alone.
    ///
    /// `Bool`. Gray squares are behind it then.
    fileprivate(set) var isVideoHidden = false

    /// `size` is how large the video is on the screen.
    ///
    /// `PictureSize?`. In pixels of the screen. `nil` if there is no place for it.
    fileprivate(set) var size: PictureSize?
  }

  /// `states` tells how the drawing gets on.
  ///
  /// `AsyncStream<PreviewScreen.State>`. Only the newest one is kept. It ends when the drawing
  /// thread has ended.
  let states: AsyncStream<PreviewScreen.State>

  /// `stateReport` fills `states`.
  ///
  /// `AsyncStream<PreviewScreen.State>.Continuation`. The drawing thread uses it.
  private let stateReport: AsyncStream<PreviewScreen.State>.Continuation

  /// `changes` tells whenever another picture of the video is seen.
  ///
  /// `AsyncStream<Void>`. If nobody has listened for a while, this is told only once. It ends when
  /// the drawing thread has ended.
  let changes: AsyncStream<Void>

  /// `changeReport` fills `changes`.
  ///
  /// `AsyncStream<Void>.Continuation`. The drawing thread uses it.
  private let changeReport: AsyncStream<Void>.Continuation

  /// `content` is what the drawing thread finds when it looks.
  ///
  /// `Mutex<Letter>`. Empty at first.
  private let content = Mutex(Letter())

  /// `bell` wakes the drawing thread.
  ///
  /// `Bell`. The player rings it too.
  private let bell: Bell

  /// `letter` is what the drawing thread finds now.
  ///
  /// `Letter`. A copy.
  var letter: Letter { content.withLock { $0 } }

  /// `init(ringing:)` creates an empty mailbox.
  ///
  /// - Parameter bell: `Bell`. Rings whenever something is changed.
  init(ringing bell: Bell) {
    self.bell = bell
    (states, stateReport) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    (changes, changeReport) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
  }

  /// `deinit` tells the interface that nothing more will come.
  deinit {
    stateReport.finish()
    changeReport.finish()
  }

  /// `show(_:)` changes what is drawn onto the video.
  ///
  /// - Parameter overlay: `(any Overlay)?`. `nil` for nothing.
  func show(_ overlay: (any Overlay)?) {
    content.withLock {
      $0.overlay = overlay
      $0.version += 1
    }
    bell.ring()
  }

  /// `hideVideo(_:)` shows the overlay alone, or on the video again.
  ///
  /// - Parameter isHidden: `Bool`. `true` to see the overlay alone.
  func hideVideo(_ isHidden: Bool) {
    content.withLock {
      $0.isVideoHidden = isHidden
      $0.version += 1
    }
    bell.ring()
  }

  /// `resize(to:)` changes how large the video is.
  ///
  /// - Parameter size: `PictureSize?`. In pixels of the screen. `nil` if there is no place for it.
  func resize(to size: PictureSize?) {
    content.withLock { $0.size = size }
    bell.ring()
  }

  /// `report(_:)` tells the interface how the drawing gets on.
  ///
  /// - Parameter state: `PreviewScreen.State`. It must be another one than before.
  func report(_ state: PreviewScreen.State) {
    stateReport.yield(state)
  }

  /// `reportChange()` tells the interface that another picture of the video is seen.
  func reportChange() {
    changeReport.yield()
  }
}
