// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Telemetry

/// `DiskInquiry` asks the disk for the pictures of a period.
///
/// ## Purpose
///
/// Apple's player does not tell why a picture stays away. It can be damaged, macOS can have left it
/// out, or the Mac is busy. But the disk can also be gone, or still asleep. Only the disk itself
/// can tell, so the app reads the pictures that are missing.
///
/// This also helps if nothing is wrong. macOS keeps for a while what was read, so its player gets
/// it at once if it is needed soon.
///
/// The answer is forgotten together with this. So whoever does not want to know it any more only
/// has to let go of this.
@MainActor final class DiskInquiry {
  /// `period` is when the pictures appear that the disk is asked for.
  ///
  /// `Range<VideoTime>`. In the whole recording. It can go beyond its start and its end.
  let period: Range<VideoTime>

  /// `isAnswered` tells whether the disk has answered.
  ///
  /// `Bool`. `false` as long as it is reading.
  private(set) var isAnswered = false

  /// `work` reads the pictures.
  ///
  /// `Task<Void, Never>?`. `nil` only before it has started.
  private var work: Task<Void, Never>?

  /// `init(for:of:then:)` begins to read.
  ///
  /// - Parameters:
  ///   - period: `Range<VideoTime>`. When the pictures appear.
  ///   - recording: `JoinedVideo`. Knows where they are stored.
  ///   - use: `(FileError?) -> Void`. Gets the answer. `nil` if all of them can be read.
  init(
    for period: Range<VideoTime>, of recording: JoinedVideo,
    then use: @escaping @MainActor (FileError?) -> Void
  ) {
    self.period = period
    work = Task { [weak self] in
      var problem: FileError?
      do throws(FileError) {
        try await recording.checkPictures(during: period)
      } catch {
        problem = error
      }
      guard let self else { return }
      isAnswered = true
      use(problem)
    }
  }

  /// `deinit` stops reading.
  deinit { work?.cancel() }
}
