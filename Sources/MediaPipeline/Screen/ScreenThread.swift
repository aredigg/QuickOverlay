// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayRendering
import QuartzCore

/// `ScreenThread` is the thread that draws onto the screen.
///
/// ## Purpose
///
/// A picture must be ready each time the screen can show one. The interface is sometimes busy for
/// longer than that, for example when it opens a menu. So the drawing does not depend on it.
///
/// A display link of macOS tells when to draw. It needs a thread that is always there for it, which
/// the threads of Swift's tasks are not.
final class ScreenThread: Thread {
  /// `pictures` hands out the pictures of the video.
  ///
  /// `PlayerPictures`. All of the same recording.
  private let pictures: PlayerPictures

  /// `layer` is the place on the screen.
  ///
  /// `CAMetalLayer`. The interface puts it into a window, and moves it there.
  private let layer: CAMetalLayer

  /// `processor` does the work.
  ///
  /// `GraphicsProcessor`. Shared with everything else that is drawn.
  private let processor: GraphicsProcessor

  /// `mailbox` connects the thread with the interface.
  ///
  /// `ScreenMailbox`. It has the overlay and the size.
  private let mailbox: ScreenMailbox

  /// `init(of:for:on:with:)` prepares the thread.
  ///
  /// - Parameters:
  ///   - pictures: `PlayerPictures`. The pictures of the video.
  ///   - layer: `CAMetalLayer`. The place on the screen. From now on, only this thread changes the
  ///     size of its pictures.
  ///   - processor: `GraphicsProcessor`. Does the work.
  ///   - mailbox: `ScreenMailbox`. Has the overlay and the size.
  init(
    of pictures: PlayerPictures, for layer: CAMetalLayer, on processor: GraphicsProcessor,
    with mailbox: ScreenMailbox
  ) {
    self.pictures = pictures
    self.layer = layer
    self.processor = processor
    self.mailbox = mailbox
    super.init()
    name = "Screen"
    qualityOfService = .userInteractive
  }

  /// `main()` draws until the thread is closed.
  ///
  /// The screen can only call while the run loop turns. While the display is asleep, it never
  /// calls. So the loop ends at least once in a second, to look if the thread shall go on. While
  /// nothing changes, there is no loop, and the thread rests.
  override func main() {
    do throws(RenderingError) {
      let painter = try ScreenPainter(of: pictures, for: layer, on: processor, with: mailbox)
      let link = CAMetalDisplayLink(metalLayer: layer)
      link.delegate = painter
      link.isPaused = true
      link.add(to: .current, forMode: .default)
      while !isCancelled {
        if link.isPaused {
          painter.rest()
          link.isPaused = !painter.adjust()
        } else {
          _ = autoreleasepool { CFRunLoopRunInMode(.defaultMode, 1, true) }
        }
      }
      link.invalidate()
    } catch {
      mailbox.report(.failed(error))
    }
  }

  /// `close()` ends the thread.
  ///
  /// It can be resting, so the bell wakes it.
  func close() {
    cancel()
    pictures.bell.ring()
  }
}
