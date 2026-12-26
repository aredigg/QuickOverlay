// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `MovieIndex` is the part of a video file that describes everything else.
///
/// ## Purpose
///
/// Reads as much as possible from it. A damaged track does not make the others useless.
struct MovieIndex {
  /// `boxes` holds everything in the index.
  ///
  /// `[Box]`. In the order of the file.
  let boxes: [Box]

  /// `tracks` holds all tracks that can be used.
  ///
  /// `[MovieTrack]`. In the order of the file.
  let tracks: [MovieTrack]

  /// `identity` tells the video from all others.
  ///
  /// `MovieIdentity`. Depends on everything in the index.
  let identity: MovieIdentity

  /// `problems` tells what is wrong.
  ///
  /// `[FileError]`. Empty for a file without faults.
  let problems: [FileError]

  /// `init(_:fragments:fileSize:)` reads the content of the box `moov`.
  ///
  /// - Parameters:
  ///   - content: `ByteView`. All of its bytes.
  ///   - fragments: `[MovieFragment]`. Samples that were added after the index.
  ///   - fileSize: `Int`. The length of the file in bytes.
  /// - Throws: `FileError`. `damaged` if it does not tell how the video counts its time, because no
  ///   app can play it then.
  init(_ content: ByteView, fragments: [MovieFragment] = [], fileSize: Int) throws(FileError) {
    var problems: [FileError] = []
    identity = MovieIdentity(size: fileSize, fingerprint: content.fingerprint)
    boxes = content.boxes(noting: &problems)
    guard let header = boxes["mvhd"] else { throw content.damage() }
    let movie = try TimeHeader(header)
    let defaults = SampleDefaults.list(in: boxes["mvex"]?.boxes(noting: &problems) ?? [])
    let added = MovieFragment.tracks(in: fragments, defaults: defaults, noting: &problems)
    var tracks: [MovieTrack] = []
    for box in boxes where box.type == "trak" {
      do {
        tracks.append(
          try MovieTrack(
            box.content, movie: movie, fragments: added, fileSize: fileSize, noting: &problems))
      } catch {
        problems.append(error)
      }
    }
    self.tracks = tracks
    self.problems = problems
  }
}
