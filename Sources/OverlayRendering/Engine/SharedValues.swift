// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Metal

/// `SharedValues` is memory that the app fills and the graphics processor reads.
///
/// ## Purpose
///
/// The memory grows when a frame needs more, and is then kept. Playback therefore does not ask
/// macOS for memory in every frame.
struct SharedValues<Value: BitwiseCopyable> {
  /// `buffer` is the memory.
  ///
  /// `any MTLBuffer`. Can be larger than what is stored.
  private(set) var buffer: any MTLBuffer

  /// `init(on:count:)` reserves the memory.
  ///
  /// - Parameters:
  ///   - device: `any MTLDevice`. The graphics processor that reads the values.
  ///   - count: `Int`. How many values fit at first. At least 1.
  /// - Throws: `RenderingError`. If there is not enough memory.
  init(on device: any MTLDevice, count: Int) throws(RenderingError) {
    buffer = try Self.memory(for: count, on: device)
  }

  /// `store(_:)` replaces all values.
  ///
  /// - Parameter values: `[Value]`. The new values. The graphics processor must not be reading the
  ///   old ones.
  /// - Throws: `RenderingError`. If there is not enough memory.
  mutating func store(_ values: [Value]) throws(RenderingError) {
    let room = buffer.length / MemoryLayout<Value>.stride
    if values.count > room {
      buffer = try Self.memory(for: max(values.count, 2 * room), on: buffer.device)
    }
    values.withUnsafeBytes { bytes in
      let memory = unsafe UnsafeMutableRawBufferPointer(
        start: buffer.contents(), count: buffer.length)
      unsafe memory.copyMemory(from: bytes)
    }
  }

  /// `memory(for:on:)` asks macOS for memory.
  ///
  /// - Parameters:
  ///   - count: `Int`. How many values must fit.
  ///   - device: `any MTLDevice`. The graphics processor that reads them.
  /// - Returns: `any MTLBuffer`. Memory that both can use without copying.
  /// - Throws: `RenderingError`. If there is not enough memory.
  private static func memory(
    for count: Int, on device: any MTLDevice
  ) throws(RenderingError) -> any MTLBuffer {
    let length = count * MemoryLayout<Value>.stride
    guard let buffer = device.makeBuffer(length: length, options: .storageModeShared) else {
      throw .outOfMemory
    }
    return buffer
  }
}
