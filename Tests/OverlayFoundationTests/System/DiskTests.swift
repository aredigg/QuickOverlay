// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import TestSupport
import Testing

/// `DiskTests` guards that the app knows which of its files are on a disk.
@Suite(.timeLimit(.minutes(1))) struct DiskTests {
  /// `everyFileKnowsItsDisk()` fails if the app closes videos on another disk than the one that is
  /// ejected, or if it does not find those that it must close.
  @Test func everyFileKnowsItsDisk() async throws {
    let card = try await TestDisk()
    let folder = try TemporaryFolder(with: ["a": "1", "b": "2"])
    let copy = card.place.appending(path: "a")
    try Data("1".utf8).write(to: copy)
    let files = [folder.place.appending(path: "a"), folder.place.appending(path: "b"), copy]
    var disks: [Disk?] = []
    for file in files { disks.append(try await DiskFile(file).disk) }
    #expect(disks[0] != nil && disks[0] == disks[1] && disks[0] != disks[2])
    #expect(Disk(of: card.place) == disks[2] && Disk(of: folder.place) == disks[0])
    #expect(MemoryFile([]).disk == nil)
    #expect(try await card.eject())
    #expect(Disk(of: copy) == nil)
  }

  /// `openFilesAreCounted()` fails if the app says that a disk can be ejected although it still has
  /// a file there, or if it waits for files that are closed.
  @Test func openFilesAreCounted() async throws {
    let card = try await TestDisk()
    let place = card.place.appending(path: "film")
    try Data("1".utf8).write(to: place)
    let disk = try #require(Disk(of: card.place))
    #expect(!disk.isInUse)
    var file: DiskFile? = try await DiskFile(place)
    #expect(file != nil && disk.isInUse)
    file = nil
    #expect(!disk.isInUse)
  }
}
