// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import OverlayFoundation
import TestSupport
import Testing

/// `EjectionWatcherTests` guards that the user can eject a disk while the app has files there.
///
/// The disks are real, because only macOS can tell whether it can eject them. It asks every watcher
/// about each of them. So these tests run one after the other, or they would wait for each other.
@Suite(.serialized, .timeLimit(.minutes(1))) @MainActor struct EjectionWatcherTests {
  /// `Shelf` holds the open files of a test.
  ///
  /// ## Purpose
  ///
  /// Whoever is told to let go of a disk must be able to close them.
  private final class Shelf {
    /// `files` are open.
    ///
    /// `[DiskFile]`. The next one that will be closed comes last.
    var files: [DiskFile] = []

    /// `count` is how often somebody has asked to let go of the disk.
    ///
    /// `Int`. 0 at first.
    var count = 0
  }

  /// `shelf(of:holding:)` puts files onto a disk, and opens them.
  ///
  /// - Parameters:
  ///   - card: `borrowing TestDisk`. The disk.
  ///   - count: `Int`. How many files.
  /// - Returns: `Shelf`. The open files.
  /// - Throws: `any Error`. If one of them cannot be written or opened.
  private func shelf(of card: borrowing TestDisk, holding count: Int) async throws -> Shelf {
    let shelf = Shelf()
    for number in 0..<count {
      let place = card.place.appending(path: "\(number)")
      try Data("1".utf8).write(to: place)
      shelf.files.append(try await DiskFile(place))
    }
    return shelf
  }

  /// `aDiskIsLetGo()` fails if macOS cannot eject a disk at the first attempt, because the app has
  /// not closed all of its files there in time.
  ///
  /// The last file is closed a moment later than the others. This can happen with files that are
  /// being opened, and with those of Apple's player. Without the watcher, nobody closes them.
  @Test func aDiskIsLetGo() async throws {
    let card = try await TestDisk()
    let shelf = try await shelf(of: card, holding: 3)
    let disk = try #require(Disk(of: card.place))
    #expect(try await !card.eject())
    let watcher = EjectionWatcher {
      guard $0 == disk else { return }
      shelf.files.removeLast()
      shelf.count += 1
    }
    #expect(try await card.eject())
    #expect(watcher != nil && shelf.count == 3 && Disk(of: card.place) == nil)
  }

  /// `otherDisksAreLeftAlone()` fails if the app has work with a disk where it has no files, or if
  /// it still answers after it was told not to.
  @Test func otherDisksAreLeftAlone() async throws {
    let card = try await TestDisk()
    let shelf = try await shelf(of: card, holding: 1)
    let disk = try #require(Disk(of: card.place))
    var watcher = EjectionWatcher { if $0 == disk { shelf.count += 1 } }
    #expect(watcher != nil)
    watcher = nil
    #expect(try await !card.eject())
    shelf.files = []
    watcher = EjectionWatcher { if $0 == disk { shelf.count += 1 } }
    #expect(try await card.eject())
    #expect(shelf.count == 0)
  }

  /// `nobodyWaitsForEver()` fails if macOS thinks that the app hangs, because it does not answer
  /// while it still needs a file.
  @Test func nobodyWaitsForEver() async throws {
    let card = try await TestDisk()
    let shelf = try await shelf(of: card, holding: 1)
    let disk = try #require(Disk(of: card.place))
    let watcher = EjectionWatcher(limit: .milliseconds(300)) { if $0 == disk { shelf.count += 1 } }
    let start = ContinuousClock.now
    #expect(try await !card.eject())
    let time = ContinuousClock.now - start
    #expect(watcher != nil && shelf.count > 1)
    #expect(time > .milliseconds(300) && time < .seconds(5))
    shelf.files = []
    #expect(try await card.eject())
  }
}
