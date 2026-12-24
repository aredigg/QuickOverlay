// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `MovieFragment` describes samples that were added to a file after its index.
///
/// ## Purpose
///
/// Phones and some cameras write a video in fragments, so that a crash does not cost the whole
/// recording. Each fragment describes the samples of a few seconds, for all tracks.
struct MovieFragment {
  /// `position` is where the fragment starts.
  ///
  /// `Int`. In bytes from the start of the file. Places in the fragment are counted from here.
  let position: Int

  /// `content` is the content of the box `moof`.
  ///
  /// `ByteView`. All of its bytes.
  let content: ByteView

  /// `tracks(in:defaults:noting:)` sorts the samples of all fragments by their track.
  ///
  /// Fragments are numbered one by one. The first one that is missing or damaged ends the
  /// recording, as in Apple's player, because nobody knows when later samples were recorded.
  ///
  /// - Parameters:
  ///   - fragments: `[MovieFragment]`. In the order of the file.
  ///   - defaults: `[UInt32: SampleDefaults]`. What the index says about the samples of each track.
  ///   - problems: `inout [FileError]`. The first fault is added to it.
  /// - Returns: `[UInt32: [TrackFragment]]`. Everything before the first fault, by the number of
  ///   the track.
  static func tracks(
    in fragments: [MovieFragment], defaults: [UInt32: SampleDefaults],
    noting problems: inout [FileError]
  ) -> [UInt32: [TrackFragment]] {
    var tracks: [UInt32: [TrackFragment]] = [:]
    var expected: UInt32?
    do throws(FileError) {
      for fragment in fragments {
        var faults: [FileError] = []
        let boxes = fragment.content.boxes(noting: &faults)
        guard let header = boxes["mfhd"] else { throw fragment.content.damage() }
        let number = try header.number(at: 4, as: UInt32.self)
        guard number == expected ?? number else { throw header.damage() }
        expected = number &+ 1
        var previous: TrackFragment?
        for box in boxes where box.type == "traf" {
          let track = try TrackFragment(
            box.content, fragment: fragment.position, previous: previous, defaults: defaults)
          tracks[track.track, default: []].append(track)
          previous = track
        }
        if let fault = faults.first { throw fault }
      }
    } catch {
      problems.append(error)
    }
    return tracks
  }
}
