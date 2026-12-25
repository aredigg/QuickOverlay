// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Metal
import OverlayFoundation
import OverlayModel

/// `OutlineStore` keeps the cells of outlines in memory that the graphics processor can read.
///
/// ## Purpose
///
/// The same letters are drawn in every frame. Cutting them into cells takes far longer than drawing
/// them, so it is only done when a letter is new, or when it becomes much larger or smaller.
struct OutlineStore {
  /// `Key` is an outline in a certain detail.
  ///
  /// ## Purpose
  ///
  /// Finds cells that were prepared before.
  private struct Key: Hashable {
    /// `outline` is the shape.
    ///
    /// `ObjectIdentifier`. Comparing objects is much faster than comparing curves.
    let outline: ObjectIdentifier

    /// `detail` tells for which sizes the cells are made.
    ///
    /// `Int`. The same number as in ``OutlineGrid``.
    let detail: Int
  }

  /// `Prepared` is an outline that is ready for use.
  ///
  /// ## Purpose
  ///
  /// Holds on to the outline. Another object could otherwise get the same identifier later.
  private struct Prepared {
    /// `outline` is the shape.
    ///
    /// `Outline`. Is not read again.
    let outline: Outline

    /// `cells` is the memory with the cells, followed by their pieces.
    ///
    /// `any MTLBuffer`. Never changes.
    let cells: any MTLBuffer
  }

  /// `device` is where the memory belongs to.
  ///
  /// `any MTLDevice`. The graphics processor that draws.
  private let device: any MTLDevice

  /// `prepared` holds the outlines that were used last.
  ///
  /// `RecentValues<Key, Prepared>`. Up to twice 32 MB. A letter needs about 2 KB, and a shape that
  /// fills a picture in 4K needs 1 MB.
  private var prepared = RecentValues<Key, Prepared>(limit: 32 << 20) { $0.cells.length }

  /// `init(on:)` creates an empty store.
  ///
  /// - Parameter device: `any MTLDevice`. The graphics processor that draws.
  init(on device: any MTLDevice) {
    self.device = device
  }

  /// `cells(of:)` finds the cells of an outline, or prepares them.
  ///
  /// - Parameter used: `UsedOutline`. The outline and its grid.
  /// - Returns: `any MTLBuffer`. The cells, followed by their pieces. Whoever draws with it must
  ///   hold on to it, because the store can drop it when it needs room.
  /// - Throws: `RenderingError`. If there is not enough memory.
  mutating func cells(of used: UsedOutline) throws(RenderingError) -> any MTLBuffer {
    let key = Key(outline: ObjectIdentifier(used.outline), detail: used.grid.detail)
    let device = device
    return try prepared.value(for: key) { () throws(RenderingError) in
      let cut = OutlineCells(used.outline, in: used.grid)
      return Prepared(outline: used.outline, cells: try Self.memory(for: cut, on: device))
    }.cells
  }

  /// `memory(for:on:)` copies cells and their pieces into new memory.
  ///
  /// - Parameters:
  ///   - cut: `OutlineCells`. The outline.
  ///   - device: `any MTLDevice`. The graphics processor that reads them.
  /// - Returns: `any MTLBuffer`. The cells, followed by their pieces.
  /// - Throws: `RenderingError`. If there is not enough memory.
  private static func memory(
    for cut: OutlineCells, on device: any MTLDevice
  ) throws(RenderingError) -> any MTLBuffer {
    let start = cut.cells.count * MemoryLayout<OutlineCells.Cell>.stride
    let length = start + cut.pieces.count * MemoryLayout<OutlineCells.Piece>.stride
    guard let buffer = device.makeBuffer(length: length, options: .storageModeShared) else {
      throw .outOfMemory
    }
    let memory = unsafe UnsafeMutableRawBufferPointer(start: buffer.contents(), count: length)
    cut.cells.withUnsafeBytes { unsafe memory.copyMemory(from: $0) }
    cut.pieces.withUnsafeBytes { bytes in
      unsafe UnsafeMutableRawBufferPointer(rebasing: memory[start...]).copyMemory(from: bytes)
    }
    return buffer
  }
}
