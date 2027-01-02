// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation
import Synchronization

/// `SleepyFile` is a file on a disk that does not always answer.
///
/// ## Purpose
///
/// An external disk that rests needs some seconds until it turns again. A server that is gone may
/// never answer. Here, a test decides how long this takes.
public final class SleepyFile: ReadableFile {
  /// `State` tells what the disk does.
  ///
  /// ## Purpose
  ///
  /// Readers can come from any thread, also while the disk wakes up.
  private struct State {
    /// `isAsleep` tells that the disk does not answer.
    ///
    /// `Bool`. `false` at first.
    var isAsleep = false

    /// `waiting` are those who want to read something.
    ///
    /// `[CheckedContinuation<FileError?, Never>]`. Each one learns why it cannot be read, or gets
    /// `nil` if it can. Empty as long as the disk answers.
    var waiting: [CheckedContinuation<FileError?, Never>] = []
  }

  /// `size` is the length of the file.
  ///
  /// `Int`. In bytes. It is known also while the disk sleeps.
  public var size: Int { file.size }

  /// `file` has the content.
  ///
  /// `any ReadableFile`. It answers at once.
  private let file: any ReadableFile

  /// `state` tells what the disk does.
  ///
  /// `Mutex<State>`. The disk is awake at first.
  private let state = Mutex(State())

  /// `waitingCount` is how many readers wait for the disk.
  ///
  /// `Int`. 0 as long as it answers.
  public var waitingCount: Int { state.withLock { $0.waiting.count } }

  /// `init(_:)` puts a file onto such a disk.
  ///
  /// - Parameter file: `any ReadableFile`. Has the content.
  public init(_ file: any ReadableFile) {
    self.file = file
  }

  /// `fallAsleep()` lets everybody wait who wants to read something from now on.
  public func fallAsleep() {
    state.withLock { $0.isAsleep = true }
  }

  /// `wakeUp(with:)` gives everybody an answer who waits for one.
  ///
  /// - Parameter error: `FileError?`. Why the disk cannot deliver what they want. If it is left
  ///   out, they get it. In both cases, the disk works again for all others.
  public func wakeUp(with error: FileError? = nil) {
    let waiting = state.withLock { state in
      defer { state = State() }
      return state.waiting
    }
    for reader in waiting { reader.resume(returning: error) }
  }

  /// `answerOne()` lets the disk deliver one piece, and sleep on.
  ///
  /// It is the one that was asked for first. Nothing happens if nobody waits.
  public func answerOne() {
    let first = state.withLock { $0.waiting.isEmpty ? nil : $0.waiting.removeFirst() }
    first?.resume(returning: nil)
  }

  /// `bytes(in:)` reads one part of the file, as soon as the disk is awake.
  ///
  /// - Parameter range: `Range<Int>`. The part to read.
  /// - Returns: `[UInt8]`. All bytes of the part.
  /// - Throws: `FileError`. What the test has chosen, or the same as the file with the content.
  public func bytes(in range: Range<Int>) async throws(FileError) -> [UInt8] {
    let error = await withCheckedContinuation { reader in
      let isAwake = state.withLock { state in
        if state.isAsleep { state.waiting.append(reader) }
        return !state.isAsleep
      }
      if isAwake { reader.resume(returning: nil) }
    }
    if let error { throw error }
    return try await file.bytes(in: range)
  }
}
