// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MediaPipeline
import Observation
import OverlayModel
import OverlayRendering

/// `ClipScreens` are the places where a recording is seen.
///
/// ## Purpose
///
/// The user can have the video once more in a window of its own, for example on another display or
/// in full screen. Both show the same picture with the same items, each as sharp as its place
/// allows.
@Observable @MainActor final class ClipScreens {
  /// `main` is the one in the window of the project.
  ///
  /// `PreviewScreen`. Always there.
  let main: PreviewScreen

  /// `second` is the one in the window of the video.
  ///
  /// `PreviewScreen?`. `nil` while there is no such window.
  private(set) var second: PreviewScreen?

  /// `pictures` are those of the recording.
  ///
  /// `PlayerPictures`. They belong to `main`. The second screen gets its own from them.
  private let pictures: PlayerPictures

  /// `processor` does the work for both.
  ///
  /// `GraphicsProcessor`. Only of this recording.
  private let processor: GraphicsProcessor

  /// `init(of:on:)` prepares the first screen.
  ///
  /// - Parameters:
  ///   - pictures: `PlayerPictures`. Those of the recording.
  ///   - processor: `GraphicsProcessor`. Does the work.
  init(of pictures: PlayerPictures, on processor: GraphicsProcessor) {
    (self.pictures, self.processor) = (pictures, processor)
    main = PreviewScreen(of: pictures, on: processor)
  }

  /// `number` tells which picture of the recording is seen.
  ///
  /// `Int?`. Its place in the list of all pictures. `nil` if nothing was seen yet since the last
  /// jump. Each screen tells when this changes, because macOS lets a screen rest that is covered.
  var number: Int? {
    let others = second?.number
    return main.number ?? others
  }

  /// `isVideoHidden` tells if the overlay is seen alone.
  ///
  /// `Bool`. The same for both screens.
  var isVideoHidden: Bool {
    get { main.isVideoHidden }
    set { for screen in [main, second] { screen?.isVideoHidden = newValue } }
  }

  /// `error` tells why a picture could not be drawn.
  ///
  /// `RenderingError?`. `nil` if all is well on both screens.
  var error: RenderingError? {
    for case .failed(let error) in [main.state, second?.state] { return error }
    return nil
  }

  /// `show(_:)` changes what is drawn onto the video.
  ///
  /// - Parameter overlay: `any Overlay`. The same for both screens.
  func show(_ overlay: any Overlay) {
    main.show(overlay)
    second?.show(overlay)
  }

  /// `beSeenTwice(_:)` opens or closes the second screen.
  ///
  /// - Parameter isWanted: `Bool`. Whether there is a window for it. Nothing happens if it is the
  ///   same as before.
  func beSeenTwice(_ isWanted: Bool) {
    guard isWanted != (second != nil) else { return }
    second = isWanted ? PreviewScreen(of: pictures.forAnotherScreen(), on: processor) : nil
    second?.show(main.overlay)
    second?.isVideoHidden = isVideoHidden
  }
}
