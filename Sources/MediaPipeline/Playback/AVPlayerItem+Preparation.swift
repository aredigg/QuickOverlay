// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import Observation

extension AVPlayerItem {
  /// `whenPrepared()` waits until macOS knows whether it can play the recording.
  ///
  /// This does not end earlier if the task is cancelled. macOS goes on with its work on another
  /// thread. If the player is given up meanwhile, the app crashes in about one of 3000 cases. So
  /// the work has a task of its own, which nobody can cancel.
  @MainActor func whenPrepared() async {
    await Task {
      for await isDecided in Observations({ self.status != .unknown }) where isDecided { break }
    }.value
  }
}
