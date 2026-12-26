// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import OverlayFoundation
import TestSupport
import Testing

@testable import OverlayModel

/// `MediaReferenceTests` guards what a project knows about its videos.
@Suite struct MediaReferenceTests {
  /// `theOldBookmarkIsBetterThanNone()` fails if a video that was moved cannot be found the next
  /// time, only because macOS could not make another bookmark.
  @Test func theOldBookmarkIsBetterThanNone() async throws {
    try await TemporaryFolder.use(with: ["a.mp4": ""]) { folder in
      let place = folder.appending(path: "a.mp4")
      let bookmark = try #require(await FileBookmark(place))
      let identity = MovieIdentity(size: 1, fingerprint: Data())
      let file = MediaReference(place, bookmark: bookmark, identity: identity)
      let moved = file.moved(to: folder.appending(path: "b.mp4"), bookmark: nil)
      #expect(moved.bookmark == bookmark && moved.place != place)
    }
  }
}
