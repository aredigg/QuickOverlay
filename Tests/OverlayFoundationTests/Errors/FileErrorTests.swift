// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import System
import Testing

@testable import OverlayFoundation

/// `FileErrorTests` guards that the user is told the right reason.
@Suite struct FileErrorTests {
  /// `reasonsAreKeptApart(_:as:)` fails if a problem would be explained in the wrong way.
  ///
  /// - Parameters:
  ///   - code: `Errno`. What the Mac reports. `notPermitted` comes from the privacy settings, and
  ///     `ioError` from a memory card that was pulled out.
  ///   - error: `FileError`. The reason that the app must give.
  @Test(arguments: [
    (Errno.noSuchFileOrDirectory, FileError.missing),
    (.notDirectory, .missing),
    (.permissionDenied, .forbidden),
    (.notPermitted, .forbidden),
    (.ioError, .unreadable(.ioError)),
    (.tooManyOpenFiles, .unreadable(.tooManyOpenFiles)),
  ])
  func reasonsAreKeptApart(_ code: Errno, as error: FileError) {
    #expect(FileError(code) == error)
  }
}
