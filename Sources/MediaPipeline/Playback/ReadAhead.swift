// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Telemetry

/// `ReadAhead` reads the next pictures before the player needs them.
///
/// ## Purpose
///
/// At high speeds and backwards, Apple's player asks for each part of the file when it is almost
/// too late. From a hard disk, the video then stands still for a second or more, again and again.
/// The disk is fast enough if everything is read in order, and in large pieces.
///
/// It stops as soon as nobody holds on to this any more.
@MainActor final class ReadAhead {
  /// `storage` knows where the pictures are.
  ///
  /// `Task<PictureStorage, Never>`. It is ready after some milliseconds.
  private let storage: Task<PictureStorage, Never>

  /// `isBackwards` tells the direction.
  ///
  /// `Bool`. It never changes.
  let isBackwards: Bool

  /// `period` is what should be read by now.
  ///
  /// `Range<VideoTime>`. It moves along with the player.
  private var period: Range<VideoTime>

  /// `latest` is the piece that was read last.
  ///
  /// `Int?`. Its place in the list of all pieces. `nil` before the first one.
  private var latest: Int?

  /// `work` reads.
  ///
  /// `Task<Void, Never>?`. `nil` if everything in `period` is read.
  private var work: Task<Void, Never>?

  /// `init(from:isBackwards:)` prepares to read.
  ///
  /// - Parameters:
  ///   - storage: `Task<PictureStorage, Never>`. Knows where the pictures are.
  ///   - isBackwards: `Bool`. If `true`, the last pictures of a period are needed first.
  init(from storage: Task<PictureStorage, Never>, isBackwards: Bool) {
    self.storage = storage
    self.isBackwards = isBackwards
    period = VideoTime(nanoseconds: 0)..<VideoTime(nanoseconds: 0)
  }

  /// `deinit` stops reading.
  deinit { work?.cancel() }

  /// `follow(_:)` reads what is missing in a period.
  ///
  /// One piece is read after the other, so that the player gets its turn in between. If it has
  /// overtaken this, what lies behind it is left out.
  ///
  /// - Parameter period: `Range<VideoTime>`. From where the player is to where this should be.
  func follow(_ period: Range<VideoTime>) {
    self.period = period
    guard work == nil else { return }
    work = Task { [weak self, storage] in
      let pieces = await storage.value.pieces
      while let piece = self?.next(of: pieces) { try? await piece.read() }
      self?.work = nil
    }
  }

  /// `next(of:)` chooses the piece that is needed first.
  ///
  /// - Parameter pieces: `[PictureStorage.Piece]`. All pieces, in the order in which they are seen.
  /// - Returns: `PictureStorage.Piece?`. `nil` if everything in `period` is read.
  private func next(of pieces: [PictureStorage.Piece]) -> PictureStorage.Piece? {
    let index: Int?
    if isBackwards {
      index = pieces[..<(latest ?? pieces.count)].lastIndex {
        $0.time.lowerBound < period.upperBound
      }
    } else {
      index = pieces[(latest.map { $0 + 1 } ?? 0)...].firstIndex {
        $0.time.upperBound > period.lowerBound
      }
    }
    guard let index, pieces[index].time.overlaps(period) else { return nil }
    latest = index
    return pieces[index]
  }
}
