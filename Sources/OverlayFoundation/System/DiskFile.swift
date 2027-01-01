// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
import System

/// `DiskFile` is a file on a disk, a memory card or a network drive.
///
/// ## Purpose
///
/// Reads only the parts that are asked for, so that long videos do not fill the memory. The file is
/// not mapped into memory, because pulling out a memory card would then end the app.
///
/// Eight parts can be read at the same time, which is four to six times faster than one after the
/// other on the disk of a Mac. More at once is hardly faster.
public final class DiskFile: ReadableFile {
  /// `stepSize` is the most that is read in one step.
  ///
  /// `Int`. In bytes. The Mac refuses more than two gigabytes at once, and larger steps than this
  /// are not faster.
  private static let stepSize = 4_194_304

  /// `size` is the length that the file had when it was opened.
  ///
  /// `Int`. In bytes.
  public let size: Int

  /// `disk` tells where the file is.
  ///
  /// `Disk?`. Never `nil`. The disk cannot be ejected as long as the file is open.
  public let disk: Disk?

  /// `descriptor` is the open file.
  ///
  /// `FileDescriptor`. Every part is read from its own place, so parts cannot be mixed up.
  private let descriptor: FileDescriptor

  /// `threads` wait for the disk.
  ///
  /// `WaitingThreads`. Every file has its own, so a slow memory card holds up no other file.
  private let threads = WaitingThreads(count: 8)

  /// `init(_:)` opens a file.
  ///
  /// - Parameter place: `URL`. Where the file is.
  /// - Throws: `FileError`. `notAFile` also for addresses on the internet.
  public init(_ place: URL) async throws(FileError) {
    (descriptor, size, disk) = try await threads.run { () throws(FileError) in
      try Self.open(place)
    }
  }

  /// `deinit` closes the file, so that its disk can be ejected.
  deinit {
    try? descriptor.close()
  }

  /// `bytes(in:)` reads one part of the file.
  ///
  /// - Parameter range: `Range<Int>`. The part to read, counted in bytes from the start of the
  ///   file. The whole part is held in memory.
  /// - Returns: `[UInt8]`. All bytes of the part, never fewer.
  /// - Throws: `FileError`. `incomplete` if the part is not completely inside the file, or if the
  ///   file has become shorter since it was opened. `unreadable` if the disk was pulled out.
  ///   `cancelled` if the task was cancelled.
  public func bytes(in range: Range<Int>) async throws(FileError) -> [UInt8] {
    guard !Task.isCancelled else { throw .cancelled }
    guard range.lowerBound >= 0, range.upperBound <= size else { throw .incomplete }
    return try await threads.run { () throws(FileError) in try self.read(range) }
  }

  /// `open(_:)` opens a file, and waits until the disk is ready.
  ///
  /// The kind is looked at first, because opening a pipe waits until somebody writes to it.
  ///
  /// - Parameter place: `URL`. Where the file is.
  /// - Returns: `(descriptor: FileDescriptor, size: Int, disk: Disk)`. The open file, its length in
  ///   bytes, and where it is.
  /// - Throws: `FileError`. If there is no file that can be read.
  private static func open(
    _ place: URL
  ) throws(FileError) -> (descriptor: FileDescriptor, size: Int, disk: Disk) {
    guard let path = FilePath(place) else { throw .notAFile }
    do {
      let details = try path.stat()
      guard details.type == .regular else { throw FileError.notAFile }
      let descriptor = try FileDescriptor.open(path, .readOnly, options: .closeOnExec)
      return (descriptor, Int(details.size), Disk(details.deviceID))
    } catch let error as FileError {
      throw error
    } catch {
      throw FileError(error)
    }
  }

  /// `read(_:)` reads one part, and waits until the disk has delivered it.
  ///
  /// - Parameter range: `Range<Int>`. A part inside the file.
  /// - Returns: `[UInt8]`. All bytes of the part.
  /// - Throws: `FileError`. If the file has become shorter, or if the disk does not deliver.
  private func read(_ range: Range<Int>) throws(FileError) -> [UInt8] {
    try [UInt8](capacity: range.count) { (part) throws(FileError) in
      try unsafe part.withUnsafeMutableBufferPointer { (memory, count) throws(FileError) in
        let memory = UnsafeMutableRawBufferPointer(memory)
        while count < range.count {
          let step = unsafe memory[count...].prefix(Self.stepSize)
          let length: Int
          do {
            length = try unsafe descriptor.read(
              fromAbsoluteOffset: Int64(range.lowerBound + count),
              into: UnsafeMutableRawBufferPointer(rebasing: step))
          } catch {
            throw FileError(error)
          }
          guard length > 0 else { throw .incomplete }
          count += length
        }
      }
    }
  }
}
