// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import TestSupport
import Testing

/// `MediaErrorTests` guards what the user reads when a video cannot be used.
@Suite struct MediaErrorTests {
  /// `everyMessageHelps()` fails if a message lacks a part, or if two faults have the same message.
  @Test func everyMessageHelps() {
    ErrorMessages.check([
      MediaError.noVideos, MediaError.closedFolder, MediaError.noPictures, MediaError.alreadyAdded,
      MediaError.otherVideo, MediaError.notOpened, MediaError.ejected, MediaError.noMissingVideos,
    ])
  }
}
