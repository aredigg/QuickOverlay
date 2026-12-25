// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Synchronization
import Testing

/// `FileAccessTests` guards that the app can go on opening files, however many it has opened
/// before.
@Suite struct FileAccessTests {
  /// `everyRightIsGivenBack(isNeeded:)` fails if a right ends while a file is still in use, if it
  /// is never given back, or if the app gives back what it has never got.
  ///
  /// - Parameter isNeeded: `Bool`. `false` if the app may use the file anyway.
  @Test(arguments: [true, false]) func everyRightIsGivenBack(isNeeded: Bool) {
    let events = Mutex<[String]>([])
    let place = URL(filePath: "/videos/a.mp4")
    var first: FileAccess? = FileAccess(to: place) { place in
      events.withLock { $0.append("start \(place.lastPathComponent)") }
      return isNeeded
    } stop: { place in
      events.withLock { $0.append("stop \(place.lastPathComponent)") }
    }
    var second = first
    first = nil
    #expect(second != nil && events.withLock { $0 } == ["start a.mp4"])
    second = nil
    #expect(events.withLock { $0 } == (isNeeded ? ["start a.mp4", "stop a.mp4"] : ["start a.mp4"]))
  }
}
