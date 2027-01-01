// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ReadableFile` is a file of which any part can be read.
///
/// ## Purpose
///
/// Lets the readers of file formats work without knowing where the bytes come from. Tests give them
/// files that exist only in memory, and files that fail on purpose.
public protocol ReadableFile: Sendable {
  /// `size` is the length of the file.
  ///
  /// `Int`. In bytes.
  var size: Int { get }

  /// `disk` tells where the file is.
  ///
  /// `Disk?`. `nil` if it exists only in memory.
  var disk: Disk? { get }

  /// `bytes(in:)` reads one part of the file.
  ///
  /// Several parts can be read at the same time. Read a few at once, not all of them, because each
  /// needs memory and a thread.
  ///
  /// - Parameter range: `Range<Int>`. The part to read, counted in bytes from the start of the
  ///   file. A reader must first check that a length from the file itself is sensible, because the
  ///   whole part is held in memory.
  /// - Returns: `[UInt8]`. All bytes of the part, never fewer.
  /// - Throws: `FileError`. `incomplete` if the part is not completely inside the file. `cancelled`
  ///   if the task was cancelled, so that long work with a file ends by itself.
  func bytes(in range: Range<Int>) async throws(FileError) -> [UInt8]
}

extension ReadableFile {
  /// `disk` tells where the file is.
  ///
  /// `Disk?`. `nil` here, so that a file that is on no disk does not have to say anything.
  public var disk: Disk? { nil }

  /// `isComplete()` finds out if the file can still be read, although it was opened long ago.
  ///
  /// Only its last byte is read. It is missing if the file has become shorter. If the disk is gone,
  /// everything is.
  ///
  /// - Returns: `Bool`. `false` if it cannot be read any more. If the disk does not answer, this
  ///   waits for it.
  public func isComplete() async -> Bool {
    (try? await bytes(in: max(0, size - 1)..<size)) != nil
  }
}
