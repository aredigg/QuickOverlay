// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayModel
import OverlayRendering
import QuartzCore

/// `ScreenPainter` draws whenever the screen can show something new.
///
/// ## Purpose
///
/// The video and everything that is drawn onto it are taken from the same picture, and drawn in one
/// step. So they always fit.
///
/// A screen asks 60 to 120 times in a second. Drawing the same again would only cost power, so this
/// remembers what was drawn last.
///
/// It belongs to a ``ScreenThread``, and no other thread uses it.
final class ScreenPainter: NSObject, CAMetalDisplayLinkDelegate {
  /// `View` is everything that decides how a picture looks.
  ///
  /// ## Purpose
  ///
  /// Two pictures with the same view are the same.
  private struct View: Equatable {
    /// `version` tells which overlay is seen.
    ///
    /// `Int`. As in ``ScreenMailbox/Letter``. It also changes if the video is hidden.
    let version: Int

    /// `number` tells which picture of the video is seen.
    ///
    /// `Int?`. Its place in the list of all pictures. `nil` if there is none.
    let number: Int?

    /// `width` is how wide the picture is.
    ///
    /// `Int`. In pixels.
    let width: Int

    /// `height` is how high the picture is.
    ///
    /// `Int`. In pixels.
    let height: Int
  }

  /// `renderer` does the work.
  ///
  /// `ScreenRenderer`. Nobody else uses it.
  let renderer: ScreenRenderer

  /// `pictures` hands out the pictures of the video.
  ///
  /// `PlayerPictures`. All of the same recording.
  private let pictures: PlayerPictures

  /// `layer` is the place on the screen.
  ///
  /// `CAMetalLayer`. Only the size of its pictures is changed here.
  private let layer: CAMetalLayer

  /// `mailbox` connects this with the interface.
  ///
  /// `ScreenMailbox`. It has the overlay and the size.
  private let mailbox: ScreenMailbox

  /// `typesetter` arranges the texts of the overlay.
  ///
  /// `Typesetter`. Only for this thread.
  private let typesetter = Typesetter()

  /// `news` is how often the bell had rung when this last looked.
  ///
  /// `Int`. 0 at the start.
  private var news = 0

  /// `drawn` is what was drawn last.
  ///
  /// `View?`. `nil` before the first picture.
  private var drawn: View?

  /// `rhythm` tells how often the screen shows another picture.
  ///
  /// `ScreenRhythm`. So it is known if there is time to show all pictures of the video.
  private var rhythm = ScreenRhythm()

  /// `patience` tells how much longer this waits for the first picture of the video.
  ///
  /// `Int`. As often as the screen asks, so it is about a second. The first picture can be damaged.
  private var patience = 60

  /// `appearance` is when the user will see the first picture that was drawn without a problem.
  ///
  /// `TimeInterval?`. On the clock of the screen. `nil` if this has happened already, or if there
  /// is no such picture.
  private var appearance: TimeInterval?

  /// `state` tells how the drawing gets on.
  ///
  /// `PreviewScreen.State`. The interface learns about every change.
  private var state = PreviewScreen.State.preparing {
    didSet { if state != oldValue { mailbox.report(state) } }
  }

  /// `init(of:for:on:with:)` creates a painter.
  ///
  /// - Parameters:
  ///   - pictures: `PlayerPictures`. The pictures of the video.
  ///   - layer: `CAMetalLayer`. The place on the screen.
  ///   - processor: `GraphicsProcessor`. Does the work.
  ///   - mailbox: `ScreenMailbox`. Has the overlay and the size.
  /// - Throws: `RenderingError`. If there is not enough memory.
  init(
    of pictures: PlayerPictures, for layer: CAMetalLayer, on processor: GraphicsProcessor,
    with mailbox: ScreenMailbox
  ) throws(RenderingError) {
    self.pictures = pictures
    self.layer = layer
    self.mailbox = mailbox
    renderer = try ScreenRenderer(on: processor)
  }

  /// `rest()` waits until there is something new.
  ///
  /// The screen does not have to call in between. As long as there is no place for the pictures, it
  /// never does. If a rest lasts for longer than a second, no memory is kept for the next picture.
  func rest() {
    if !pictures.bell.wait(after: news, atMost: .seconds(1)) {
      renderer.rest()
      _ = pictures.bell.wait(after: news)
    }
    news = pictures.bell.count
  }

  /// `adjust()` lets the next pictures have the size that was asked for.
  ///
  /// - Returns: `Bool`. `false` if there is no place for them.
  func adjust() -> Bool {
    guard let size = mailbox.letter.size else { return false }
    let wanted = CGSize(width: size.width, height: size.height)
    if layer.drawableSize != wanted { layer.drawableSize = wanted }
    return true
  }

  /// `metalDisplayLink(_:needsUpdate:)` is called by the screen before each of its pictures.
  ///
  /// - Parameters:
  ///   - link: `CAMetalDisplayLink`. Calls again until it is paused.
  ///   - update: `CAMetalDisplayLink.Update`. Where to draw, and when this will be seen.
  func metalDisplayLink(
    _ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update
  ) {
    link.isPaused = !refresh(
      at: update.targetPresentationTimestamp, before: update.targetTimestamp, on: update.drawable)
  }

  /// `refresh(at:before:on:)` draws if there is something new to see.
  ///
  /// If something cannot be drawn, the old picture stays. It is not tried again before something
  /// changes, because it would hardly work then.
  ///
  /// - Parameters:
  ///   - moment: `TimeInterval`. When the picture will be on the screen, on the clock of the
  ///     screen.
  ///   - deadline: `TimeInterval`. Until when it must be drawn, on the same clock.
  ///   - drawable: `any CAMetalDrawable`. Where the screen expects it.
  /// - Returns: `Bool`. `false` if nothing happens until the bell rings.
  func refresh(
    at moment: TimeInterval, before deadline: TimeInterval, on drawable: any CAMetalDrawable
  ) -> Bool {
    news = pictures.bell.count
    guard adjust() else { return false }
    let texture = drawable.texture
    let isAdjusted = layer.drawableSize == CGSize(width: texture.width, height: texture.height)
    if drawn == nil, patience > 0 { patience -= 1 }
    if let error = renderer.settle() { fail(with: error) }
    if let appearance, deadline > appearance { (state, self.appearance) = (.showing, nil) }
    do {
      try draw(at: moment, on: drawable)
    } catch {
      fail(with: error)
    }
    let isWaiting = drawn == nil && patience > 0
    return isWaiting || !isAdjusted || appearance != nil || renderer.isBusy || pictures.isMoreComing
  }

  /// `fail(with:)` tells the interface that a picture could not be drawn.
  ///
  /// - Parameter error: `RenderingError`. What went wrong.
  private func fail(with error: RenderingError) {
    (state, appearance) = (.failed(error), nil)
  }

  /// `draw(at:on:)` draws the picture that shall be seen, unless it was drawn already.
  ///
  /// - Parameters:
  ///   - moment: `TimeInterval`. When it will be on the screen.
  ///   - drawable: `any CAMetalDrawable`. Where the screen expects it.
  /// - Throws: `RenderingError`. If it cannot be drawn.
  private func draw(
    at moment: TimeInterval, on drawable: any CAMetalDrawable
  ) throws(RenderingError) {
    let letter = mailbox.letter
    rhythm.add(moment)
    let shown = try pictures.picture(at: moment, every: rhythm.interval)
    if shown == nil, drawn == nil, patience > 0 { return }
    let view = View(
      version: letter.version, number: shown?.number, width: drawable.texture.width,
      height: drawable.texture.height)
    guard view != drawn else { return }
    let list = shown.flatMap { letter.overlay?.list(at: $0.time, with: typesetter) }
    let isAnother = view.number != drawn?.number
    drawn = view
    let video = shown.map { Backdrop.video($0.picture) } ?? .nothing
    let backdrop = letter.isVideoHidden ? .checks : video
    guard try renderer.draw(list ?? DisplayList(), over: backdrop, on: drawable) else {
      drawn = nil
      return
    }
    if isAnother { mailbox.reportChange() }
    if state != .showing { appearance = appearance ?? moment }
  }
}
