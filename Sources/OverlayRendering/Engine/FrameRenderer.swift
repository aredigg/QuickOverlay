// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Dispatch
import Metal
public import OverlayModel

/// `FrameRenderer` turns display lists into pictures.
///
/// ## Purpose
///
/// Preview, playback and export all draw through it, so they always look the same. It works on a
/// thread of its own, so a picture is on time even if the rest of the app is busy.
///
/// Several pictures can be asked for at the same time. They are started in this order. The graphics
/// processor works on more than one, so a later picture can be finished first.
public actor FrameRenderer {
  /// `slotCount` is how many pictures can be on their way at the same time.
  ///
  /// `Int`. One is drawn, one waits, and one is prepared. More would only use memory.
  private static let slotCount = 3

  /// `queue` provides the thread.
  ///
  /// `DispatchSerialQueue`. Objects that Metal hands out are released after each piece of work.
  private let queue = DispatchSerialQueue(
    label: "FrameRenderer", autoreleaseFrequency: .workItem)

  /// `unownedExecutor` makes the actor use the thread of its queue.
  ///
  /// `UnownedSerialExecutor`. Swift asks for it before each piece of work.
  public nonisolated var unownedExecutor: UnownedSerialExecutor {
    unsafe queue.asUnownedSerialExecutor()
  }

  /// `processor` does the work.
  ///
  /// `GraphicsProcessor`. Can be shared with other renderers.
  private let processor: GraphicsProcessor

  /// `slots` holds the memory for the pictures that are on their way.
  ///
  /// `[FrameSlot]`. As many as ``slotCount``.
  private let slots: [FrameSlot]

  /// `outlines` keeps the letters and shapes that were drawn last.
  ///
  /// `OutlineStore`. Shared by all slots.
  private var outlines: OutlineStore

  /// `images` keeps the images that were drawn last.
  ///
  /// `ImageStore`. Shared by all slots.
  private var images: ImageStore

  /// `free` tells which slots are not used.
  ///
  /// `[Int]`. Places in ``slots``.
  private var free: [Int]

  /// `waiting` holds the pictures that wait for a slot.
  ///
  /// `[CheckedContinuation<Int, Never>]`. The one that has waited longest comes first.
  private var waiting: [CheckedContinuation<Int, Never>] = []

  /// `init(on:)` creates a renderer.
  ///
  /// - Parameter processor: `GraphicsProcessor`. Does the work.
  /// - Throws: `RenderingError`. If there is not enough memory.
  public init(on processor: GraphicsProcessor) throws(RenderingError) {
    self.processor = processor
    var slots: [FrameSlot] = []
    for _ in 0..<Self.slotCount { slots.append(try FrameSlot(on: processor)) }
    self.slots = slots
    outlines = OutlineStore(on: processor.device)
    images = ImageStore(on: processor.device)
    free = Array(slots.indices)
  }

  /// `picture(of:over:size:encoding:)` draws a display list, on a video or on nothing.
  ///
  /// - Parameters:
  ///   - list: `DisplayList`. What to draw.
  ///   - video: `VideoPicture?`. What is behind it. It fills the whole picture. `nil` for a
  ///     transparent background.
  ///   - size: `PictureSize`. The size of the picture.
  ///   - encoding: `PictureEncoding`. What the numbers of the picture shall mean.
  /// - Returns: `DrawnPicture`. The finished picture.
  /// - Throws: `RenderingError`. If there is not enough memory, or if the system stops the work.
  public func picture(
    of list: DisplayList, over video: VideoPicture? = nil, size: PictureSize,
    encoding: PictureEncoding = .light
  ) async throws(RenderingError) -> DrawnPicture {
    let target = try processor.picture(
      width: size.width, height: size.height, storage: .shared)
    let plan = DrawingPlan(list, size: size)
    _ = try await draw(
      Frame(plan: plan, video: video, size: size, target: target, encoding: encoding))
    return DrawnPicture(size: size, encoding: encoding, pixels: Self.pixels(of: target))
  }

  /// `drawingTimes(of:over:size:encoding:)` draws one list after the other, and tells how long the
  /// graphics processor was busy with each.
  ///
  /// The pictures are thrown away, because copying them would take longer than drawing them.
  ///
  /// - Parameters:
  ///   - lists: `[DisplayList]`. What to draw.
  ///   - video: `VideoPicture?`. What is behind all of them. `nil` for a transparent background.
  ///   - size: `PictureSize`. The size of the pictures.
  ///   - encoding: `PictureEncoding`. What the numbers of the pictures shall mean.
  /// - Returns: `[Duration]`. A time for each list. Preparing the lists does not count.
  /// - Throws: `RenderingError`. If there is not enough memory, or if the system stops the work.
  public func drawingTimes(
    of lists: [DisplayList], over video: VideoPicture? = nil, size: PictureSize,
    encoding: PictureEncoding = .light
  ) async throws(RenderingError) -> [Duration] {
    let target = try processor.picture(
      width: size.width, height: size.height, storage: .private)
    var times: [Duration] = []
    for list in lists {
      let plan = DrawingPlan(list, size: size)
      let frame = Frame(
        plan: plan, video: video, size: size, target: target, encoding: encoding)
      times.append(try await draw(frame))
    }
    return times
  }

  /// `draw(_:)` fills a picture.
  ///
  /// - Parameter frame: `Frame`. What to draw, and where.
  /// - Returns: `Duration`. How long the graphics processor was busy.
  /// - Throws: `RenderingError`. If there is not enough memory, or if the system stops the work.
  private func draw(_ frame: Frame) async throws(RenderingError) -> Duration {
    let number = await takeSlot()
    defer {
      slots[number].finish()
      giveBack(number)
    }
    try slots[number].prepare(frame, with: &outlines, &images)
    return try await run(slots[number].commands).get()
  }

  /// `takeSlot()` waits until a slot is free, and reserves it.
  ///
  /// - Returns: `Int`. The place of the slot in ``slots``.
  private func takeSlot() async -> Int {
    if let number = free.popLast() { return number }
    return await withCheckedContinuation { waiting.append($0) }
  }

  /// `giveBack(_:)` hands a slot to the picture that has waited longest.
  ///
  /// - Parameter number: `Int`. The place of the slot in ``slots``.
  private func giveBack(_ number: Int) {
    if waiting.isEmpty {
      free.append(number)
    } else {
      waiting.removeFirst().resume(returning: number)
    }
  }

  /// `run(_:)` lets the graphics processor do its work, and waits until it is done.
  ///
  /// - Parameter commands: `any MTL4CommandBuffer`. What to do.
  /// - Returns: `Result<Duration, RenderingError>`. How long it took, or why it was not finished.
  private func run(_ commands: any MTL4CommandBuffer) async -> Result<Duration, RenderingError> {
    await withCheckedContinuation { continuation in
      let options = MTL4CommitOptions()
      options.addFeedbackHandler { feedback in
        let time = Duration.seconds(feedback.gpuEndTime - feedback.gpuStartTime)
        let error = feedback.error.map(RenderingError.init)
        continuation.resume(returning: error.map(Result.failure) ?? .success(time))
      }
      processor.queue.commit([commands], options: options)
    }
  }

  /// `pixels(of:)` copies a finished picture.
  ///
  /// - Parameter texture: `any MTLTexture`. The picture. The graphics processor must be done with
  ///   it.
  /// - Returns: `[SIMD4<Float16>]`. All pixels, row by row from the top left.
  private static func pixels(of texture: any MTLTexture) -> [SIMD4<Float16>] {
    let count = texture.width * texture.height
    let row = texture.width * MemoryLayout<SIMD4<Float16>>.stride
    return unsafe [SIMD4<Float16>](unsafeUninitializedCapacity: count) { memory, filled in
      guard let start = memory.baseAddress else { return }
      unsafe texture.getBytes(
        start, bytesPerRow: row,
        from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
      filled = count
    }
  }
}
