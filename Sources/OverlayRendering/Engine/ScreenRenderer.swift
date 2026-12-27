// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Dispatch
import Metal
public import OverlayModel
public import QuartzCore
import Synchronization

/// `ScreenRenderer` draws what is seen on the screen.
///
/// ## Purpose
///
/// A screen does not wait. If the graphics processor is too slow, a picture is left out, so the
/// next one is on time again. ``FrameRenderer`` is for everything that must not be left out.
///
/// It belongs to the thread that the screen calls. No other thread can use it.
public final class ScreenRenderer {
  /// `Record` collects the slots with which the graphics processor is done.
  ///
  /// ## Purpose
  ///
  /// It reports them on a thread of its own, even after the renderer is gone.
  final class Record: Sendable {
    /// `finished` names the slots, and tells what went wrong.
    ///
    /// `Mutex<[(slot: Int, error: RenderingError?)]>`. `nil` for a picture that is complete.
    private let finished = Mutex<[(slot: Int, error: RenderingError?)]>([])

    /// `finish(_:with:)` adds a slot.
    ///
    /// - Parameters:
    ///   - slot: `Int`. Its number.
    ///   - error: `(any Error)?`. As Metal reports it. `nil` if the picture is complete.
    func finish(_ slot: Int, with error: (any Error)?) {
      finished.withLock { $0.append((slot, error.map(RenderingError.init))) }
    }

    /// `empty()` takes all slots out.
    ///
    /// - Returns: `[(slot: Int, error: RenderingError?)]`. The oldest one first.
    func empty() -> [(slot: Int, error: RenderingError?)] {
      finished.withLock { finished in
        defer { finished = [] }
        return finished
      }
    }
  }

  /// `queue` takes the work.
  ///
  /// `any MTL4CommandQueue`. A queue of its own, so that nothing else that is drawn can hold up the
  /// screen.
  let queue: any MTL4CommandQueue

  /// `record` tells which slots are finished.
  ///
  /// `Record`. The graphics processor fills it.
  let record = Record()

  /// `pending` counts the pictures that are on their way.
  ///
  /// `DispatchGroup`. The renderer cannot go away before all of them are finished.
  private let pending = DispatchGroup()

  /// `slots` holds the memory for the pictures that are on their way.
  ///
  /// `FrameSlots`. Nobody else uses them.
  private let slots: FrameSlots

  /// `free` tells which slots are not used.
  ///
  /// `[Int]`. All of them at the start.
  private var free = Array(0..<FrameSlots.count)

  /// `isBusy` tells if a picture is not finished yet.
  ///
  /// `Bool`. It only becomes `false` when ``settle()`` is called.
  public var isBusy: Bool { free.count < FrameSlots.count }

  /// `init(on:)` creates a renderer.
  ///
  /// - Parameter processor: `GraphicsProcessor`. Does the work.
  /// - Throws: `RenderingError`. If there is not enough memory.
  public init(on processor: GraphicsProcessor) throws(RenderingError) {
    guard let queue = processor.device.makeMTL4CommandQueue() else { throw .outOfMemory }
    self.queue = queue
    slots = try FrameSlots(on: processor)
  }

  /// `deinit` waits for the last pictures.
  ///
  /// Metal does not hold on to the memory from which the graphics processor reads. If it was used
  /// for something else too early, any picture of the app could be spoiled.
  deinit { pending.wait() }

  /// `draw(_:over:on:)` draws a picture, and shows it as soon as possible.
  ///
  /// - Parameters:
  ///   - list: `DisplayList`. What to draw.
  ///   - video: `VideoPicture?`. What is behind it. It fills the whole picture. `nil` for black.
  ///   - drawable: `any CAMetalDrawable`. Where the screen expects the picture. Its layer comes
  ///     from ``GraphicsProcessor/makeLayer()``.
  /// - Returns: `Bool`. `false` if the graphics processor has too much to do. Nothing changes then.
  /// - Throws: `RenderingError`. If there is not enough memory.
  public func draw(
    _ list: DisplayList, over video: VideoPicture?, on drawable: any CAMetalDrawable
  ) throws(RenderingError) -> Bool {
    let target = drawable.texture
    guard let slot = free.last,
      let size = PictureSize(width: target.width, height: target.height)
    else { return false }
    let commands = try slots.prepare(
      Frame(
        plan: DrawingPlan(list, size: size), video: video, size: size, target: target,
        residency: drawable.layer.residencySet, encoding: .light),
      in: slot)
    free.removeLast()
    let options = MTL4CommitOptions()
    pending.enter()
    options.addFeedbackHandler { [record, pending] in
      record.finish(slot, with: $0.error)
      pending.leave()
    }
    queue.waitForDrawable(drawable)
    queue.commit([commands], options: options)
    queue.signalDrawable(drawable)
    drawable.present()
    return true
  }

  /// `settle()` lets go of the pictures that are finished.
  ///
  /// Call this before each picture, and until nothing is left. Otherwise the memory of the last
  /// ones stays in use, even if their video is closed.
  ///
  /// - Returns: `RenderingError?`. Why one of them could not be drawn. `nil` if all are complete.
  public func settle() -> RenderingError? {
    let finished = record.empty()
    for (slot, _) in finished {
      slots.finish(slot)
      free.append(slot)
    }
    return finished.compactMap(\.error).last
  }

  /// `rest()` lets go of the memory of videos, which is only kept for the next picture.
  ///
  /// Call this when nothing new is seen for a while. A video in 4K can need 400 MB while it is
  /// played.
  public func rest() {
    slots.rest()
  }
}
