// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation
import Synchronization

/// `MemoryFile` is a file that exists only in memory.
///
/// ## Purpose
///
/// Tests can create any file with it, also damaged ones, and files that fail on purpose. A file can
/// be larger than the memory of the Mac, because its content is made when it is read. It remembers
/// what was read.
public final class MemoryFile: ReadableFile {
  /// `size` is the length of the file.
  ///
  /// `Int`. In bytes.
  public let size: Int

  /// `disk` is where the file pretends to be.
  ///
  /// `Disk?`. `nil` for no disk.
  public let disk: Disk?

  /// `content` makes one part of the file.
  ///
  /// `(Range<Int>) throws(FileError) -> [UInt8]`. The part is always inside the file.
  private let content: @Sendable (Range<Int>) throws(FileError) -> [UInt8]

  /// `log` holds everything that was read.
  ///
  /// `Mutex<[Range<Int>]>`. In the order of reading.
  private let log = Mutex<[Range<Int>]>([])

  /// `init(size:on:content:)` creates a file with content that is made when it is read.
  ///
  /// - Parameters:
  ///   - size: `Int`. The length in bytes.
  ///   - disk: `Disk?`. Where the file pretends to be. On no disk if it is left out.
  ///   - content: `(Range<Int>) throws(FileError) -> [UInt8]`. Makes one part of the file, or fails
  ///     like a broken disk.
  public init(
    size: Int, on disk: Disk? = nil,
    content: @escaping @Sendable (Range<Int>) throws(FileError) -> [UInt8]
  ) {
    self.size = size
    self.disk = disk
    self.content = content
  }

  /// `init(_:on:)` creates a file with some content.
  ///
  /// - Parameters:
  ///   - bytes: `[UInt8]`. All of the content.
  ///   - disk: `Disk?`. Where the file pretends to be. On no disk if it is left out.
  public convenience init(_ bytes: [UInt8], on disk: Disk? = nil) {
    self.init(size: bytes.count, on: disk) { Array(bytes[$0]) }
  }

  /// `init(size:parts:)` creates a file that is mostly empty.
  ///
  /// - Parameters:
  ///   - size: `Int`. The length in bytes.
  ///   - parts: `[Int: [UInt8]]`. The content by its position. Everything else is zero.
  public convenience init(size: Int, parts: [Int: [UInt8]]) {
    self.init(size: size) { range in
      var bytes = [UInt8](repeating: 0, count: range.count)
      for (start, content) in parts {
        let common = range.clamped(to: start..<start + content.count)
        for place in common { bytes[place - range.lowerBound] = content[place - start] }
      }
      return bytes
    }
  }

  /// `reads` tells what was read.
  ///
  /// `[Range<Int>]`. In the order of reading.
  public var reads: [Range<Int>] { log.withLock { $0 } }

  /// `bytes(in:)` gives one part of the file.
  ///
  /// - Parameter range: `Range<Int>`. The part to read.
  /// - Returns: `[UInt8]`. All bytes of the part.
  /// - Throws: `FileError`. The same as for a file on a disk.
  public func bytes(in range: Range<Int>) async throws(FileError) -> [UInt8] {
    guard !Task.isCancelled else { throw .cancelled }
    guard range.lowerBound >= 0, range.upperBound <= size else { throw .incomplete }
    log.withLock { $0.append(range) }
    return try content(range)
  }
}
