// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation

/// `GPMFFile` is telemetry that another program copied out of a video.
///
/// ## Purpose
///
/// Such a file has the same content as the telemetry track, but no list of the pieces and no times.
struct GPMFFile: Sendable {
  /// `header` is what the camera wrote at the start of the video.
  ///
  /// `ByteView?`. `nil` if the file holds what the sensors recorded.
  let header: ByteView?

  /// `pieces` holds what the sensors recorded.
  ///
  /// `[GPMFPayload]`. Each lasts about one second, and has every device at most once.
  private(set) var pieces: [GPMFPayload] = []

  /// `problem` tells where the file cannot be divided any more.
  ///
  /// `FileError?`. Nothing after this place can be found. Damage inside of a piece is not here.
  private(set) var problem: FileError?

  /// `blockLength` is how much is read at once.
  ///
  /// `Int`. In bytes. About one hundred pieces.
  private static let blockLength = 1_048_576

  /// `isTelemetry(_:)` tells if a file starts like telemetry.
  ///
  /// - Parameter file: `any ReadableFile`. Any file.
  /// - Returns: `Bool`. `false` for videos and everything else.
  /// - Throws: `FileError`. If the disk does not deliver.
  static func isTelemetry(_ file: any ReadableFile) async throws(FileError) -> Bool {
    guard file.size >= 4 else { return false }
    return try ByteView(await file.bytes(in: 0..<4)).code(at: 0) == "DEVC"
  }

  /// `init(_:progress:)` reads a file from start to end.
  ///
  /// - Parameters:
  ///   - file: `any ReadableFile`. The file.
  ///   - progress: `consuming Subprogress?`. Told how much is done. `nil` if nobody wants to know.
  /// - Throws: `FileError`. If the disk does not deliver, or if the task was cancelled. Damage is
  ///   no reason to stop.
  init(
    _ file: any ReadableFile, progress: consuming Subprogress? = nil
  ) async throws(FileError) {
    let manager = progress.take()?.start(totalCount: file.size)
    var block = ByteView(try await file.bytes(in: 0..<min(file.size, Self.blockLength)))
    let isHeader = (try? GPMFEntry(block)).map { GoProHeader.isHeader($0.content) } ?? false
    header = isHeader ? block : nil
    guard !isHeader else { return }
    var offset = 0
    while problem == nil {
      let (used, needed) = try add(block)
      offset += used
      manager?.complete(count: used)
      guard file.size - offset >= 8, problem == nil else { return }
      guard needed <= file.size - offset else {
        problem = .incomplete
        return
      }
      let end = min(file.size, offset + max(needed, Self.blockLength))
      block = ByteView(try await file.bytes(in: offset..<end), position: offset)
    }
  }

  /// `add(_:)` takes all complete devices out of a part of the file.
  ///
  /// A new piece starts where a device appears again.
  ///
  /// - Parameter block: `ByteView`. Starts with a device, or with zeros.
  /// - Returns: `(used: Int, needed: Int)`. How many bytes were read, and how many the next device
  ///   has.
  /// - Throws: `FileError`. Never, because all places are inside of the block.
  private mutating func add(_ block: ByteView) throws(FileError) -> (used: Int, needed: Int) {
    var offset = 0
    while block.count - offset >= 8 {
      guard try block.number(at: offset, as: UInt32.self) != 0 else {
        offset += 4
        continue
      }
      let size = Int(try block.number(at: offset + 5, as: UInt8.self))
      let length = 8 + size * Int(try block.number(at: offset + 6, as: UInt16.self))
      guard try block.code(at: offset) == "DEVC", length <= GPMFPayload.longest else {
        problem = block.damage(at: offset)
        return (offset, 0)
      }
      guard length <= block.count - offset else { return (offset, length) }
      let device = GPMFPayload(try block.part(at: offset, count: length))
      if let last = pieces.last, last.devices.isDisjoint(with: device.devices) {
        pieces[pieces.count - 1].append(device)
      } else {
        pieces.append(device)
      }
      offset += (length + 3) / 4 * 4
    }
    return (offset, 0)
  }
}
