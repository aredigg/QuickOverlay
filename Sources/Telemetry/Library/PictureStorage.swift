// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
public import OverlayFoundation

/// `PictureStorage` knows where the pictures of each moment are on the disk.
///
/// ## Purpose
///
/// A hard disk is fast if it can read on and on, and slow if it has to look for every picture. So
/// the pictures are put together in large pieces, as they lie in their file. What is between them,
/// such as the sound, is read too.
public struct PictureStorage: Sendable {
  /// `Piece` is a part of a file that is read at once.
  ///
  /// ## Purpose
  ///
  /// Whoever reads in advance must know for which time this is enough.
  public struct Piece: Sendable {
    /// `time` is when its pictures are seen.
    ///
    /// `Range<VideoTime>`. In the whole recording. From the first start to the last end.
    public let time: Range<VideoTime>

    /// `bytes` is where it is.
    ///
    /// `Range<Int>`. In bytes from the start of its file.
    public let bytes: Range<Int>

    /// `file` has the content.
    ///
    /// `any ReadableFile`. One of the files of the recording.
    fileprivate let file: any ReadableFile

    /// `read()` reads it, and forgets it again.
    ///
    /// macOS keeps it for a while. So whoever needs it soon gets it at once.
    ///
    /// - Throws: `FileError`. Tells why it cannot be read.
    public func read() async throws(FileError) { _ = try await file.bytes(in: bytes) }
  }

  /// `pieces` are all pieces of the recording.
  ///
  /// `[Piece]`. In the order in which they are seen.
  public let pieces: [Piece]

  /// `init(of:largestPiece:)` looks where everything is, on another thread than that of the
  /// interface.
  ///
  /// This needs some milliseconds for each hour. Nothing is read from the disk.
  ///
  /// - Parameters:
  ///   - recording: `JoinedVideo`. The recording.
  ///   - largestPiece: `Int`. How many bytes are read at once. A hard disk needs less than a tenth
  ///     of a second for 16 million. Meanwhile, the player has to wait.
  @concurrent public init(of recording: JoinedVideo, largestPiece: Int = 16_000_000) async {
    var pieces: [Piece] = []
    for part in recording.parts {
      guard let (track, segments) = part.pictures else { continue }
      var problems: [FileError] = []
      let samples = track.samples(noting: &problems)
      for segment in segments {
        var piece: Piece?
        for sample in samples where segment.track.contains(sample.time.lowerBound) {
          let start = segment.videoTime(of: sample.time.lowerBound)
          let end = max(start, segment.videoTime(of: sample.time.upperBound))
          let next = Piece(time: start..<end, bytes: sample.range, file: part.video.movie.file)
          if let joined = piece.flatMap({ Self.join($0, with: next, upTo: largestPiece) }) {
            piece = joined
          } else {
            if let piece { pieces.append(piece) }
            piece = next
          }
        }
        if let piece { pieces.append(piece) }
      }
    }
    self.pieces = pieces.sorted { $0.time.lowerBound < $1.time.lowerBound }
  }

  /// `join(_:with:upTo:)` adds a picture to a piece.
  ///
  /// - Parameters:
  ///   - piece: `Piece`. What is there already.
  ///   - next: `Piece`. The next picture of the same file.
  ///   - size: `Int`. How large both can be together, in bytes.
  /// - Returns: `Piece?`. Both, with everything in between. `nil` if this is too much, or if the
  ///   next one is stored before the others.
  private static func join(_ piece: Piece, with next: Piece, upTo size: Int) -> Piece? {
    guard next.bytes.lowerBound >= piece.bytes.upperBound,
      next.bytes.upperBound - piece.bytes.lowerBound <= size
    else { return nil }
    let start = min(piece.time.lowerBound, next.time.lowerBound)
    let end = max(piece.time.upperBound, next.time.upperBound)
    return Piece(
      time: start..<end, bytes: piece.bytes.lowerBound..<next.bytes.upperBound, file: piece.file)
  }
}
