// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Metal

/// `FrameSlots` holds the memory for all frames that are on their way.
///
/// ## Purpose
///
/// The next frame is prepared while the graphics processor still draws the last one. Letters,
/// shapes and images that were drawn before are kept, because they are often drawn again.
///
/// ``FrameRenderer`` waits until a slot is free, and ``ScreenRenderer`` leaves out a picture. This
/// is why the slots do not know which of them are used.
final class FrameSlots {
  /// `count` is how many frames can be on their way at the same time.
  ///
  /// `Int`. One is drawn, one waits, and one is prepared. More would only use memory.
  static let count = 3

  /// `slots` holds the memory for each frame.
  ///
  /// `[FrameSlot]`. As many as ``count``.
  private let slots: [FrameSlot]

  /// `outlines` keeps the letters and shapes that were drawn last.
  ///
  /// `OutlineStore`. Shared by all slots.
  private var outlines: OutlineStore

  /// `images` keeps the images that were drawn last.
  ///
  /// `ImageStore`. Shared by all slots.
  private var images: ImageStore

  /// `surfaces` keeps the memory of the decoder ready.
  ///
  /// `SurfaceStore`. Shared by all slots.
  private var surfaces: SurfaceStore

  /// `init(on:)` prepares empty slots.
  ///
  /// - Parameter processor: `GraphicsProcessor`. Does the work.
  /// - Throws: `RenderingError`. If there is not enough memory.
  init(on processor: GraphicsProcessor) throws(RenderingError) {
    var slots: [FrameSlot] = []
    for _ in 0..<Self.count { slots.append(try FrameSlot(on: processor)) }
    self.slots = slots
    outlines = OutlineStore(on: processor.device)
    images = ImageStore(on: processor.device)
    surfaces = SurfaceStore(on: processor.device)
  }

  /// `prepare(_:in:)` writes all commands for a frame.
  ///
  /// - Parameters:
  ///   - frame: `Frame`. What to draw, and where.
  ///   - slot: `Int`. From 0 to ``count`` - 1. Its last frame must be finished.
  /// - Returns: `any MTL4CommandBuffer`. What the graphics processor shall do. It is only valid
  ///   until the slot is used again.
  /// - Throws: `RenderingError`. If there is not enough memory. The slot is empty then.
  func prepare(_ frame: Frame, in slot: Int) throws(RenderingError) -> any MTL4CommandBuffer {
    do {
      try slots[slot].prepare(frame, with: &outlines, &images, &surfaces)
    } catch {
      finish(slot)
      throw error
    }
    return slots[slot].commands
  }

  /// `finish(_:)` lets go of everything that was only needed for one frame.
  ///
  /// - Parameter slot: `Int`. The slot of the frame. The graphics processor must be done with it.
  func finish(_ slot: Int) {
    slots[slot].finish()
  }

  /// `rest()` lets go of the memory of videos, which is only kept for the next frame.
  ///
  /// Preparing it again takes about a thousandth of a second for each picture. So this is for the
  /// time when no frame follows soon.
  func rest() {
    surfaces.empty()
  }
}
