// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Darwin
import Dispatch
import Foundation
import OverlayFoundation
import System
import TestSupport
import Testing

/// `DiskFileTests` guards that files of any size give exactly the bytes that are asked for, and
/// that missing, damaged and slow files do no harm.
@Suite(.timeLimit(.minutes(1))) struct DiskFileTests {
  /// `anyPartCanBeRead()` fails if a part is moved, cut short or mixed with another part.
  ///
  /// The largest parts need several steps. The content repeats after a prime number of bytes, so
  /// that no step can start in the wrong place and still give the right content.
  @Test func anyPartCanBeRead() async throws {
    var generator = SeededGenerator(seed: 7)
    let block = Data((0..<65_521).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
    let content = (0..<160).reduce(into: Data()) { content, _ in content.append(block) }
    let folder = try TemporaryFolder()
    let place = folder.place.appending(path: "video.mp4")
    try content.write(to: place)
    let file = try await DiskFile(place)
    #expect(file.size == content.count)
    @Sendable func check(_ range: Range<Int>) async throws {
      let part = try await file.bytes(in: range)
      #expect(Data(part) == content[range], "\(range)")
    }
    try await withThrowingTaskGroup { group in
      let ends = [0, 1, 65_520, 4_194_304, 4_194_305, 9_000_001, content.count]
      for start in ends {
        for end in ends where end >= start {
          group.addTask { try await check(start..<end) }
        }
      }
      try await group.waitForAll()
    }
  }

  /// `placesAboveFourGigabytesCanBeRead()` fails if places or sizes are kept in too few digits.
  ///
  /// The file has a gap, so it needs almost no space on the disk.
  @Test func placesAboveFourGigabytesCanBeRead() async throws {
    let folder = try TemporaryFolder(with: ["long.mp4": ""])
    let place = folder.place.appending(path: "long.mp4")
    let writer = try FileHandle(forWritingTo: place)
    try writer.seek(toOffset: 4_294_967_294)
    try writer.write(contentsOf: Data("over".utf8))
    try writer.seek(toOffset: 4_999_999_997)
    try writer.write(contentsOf: Data("end".utf8))
    try writer.close()
    let file = try await DiskFile(place)
    #expect(file.size == 5_000_000_000)
    #expect(try await file.bytes(in: 4_294_967_294..<4_294_967_298) == Array("over".utf8))
    #expect(try await file.bytes(in: 4_999_999_997..<5_000_000_000) == Array("end".utf8))
  }

  /// `placesOutsideAreRefused(_:)` fails if a wrong length in a damaged file can crash the app, or
  /// gives bytes that are not in the file.
  ///
  /// - Parameter range: `Range<Int>`. A part that is not completely inside a file of ten bytes.
  /// - Throws: An error from the Mac if the file for the test cannot be written.
  @Test(arguments: [
    -1..<3, 8..<11, 11..<11, 0..<Int.max, Int.min..<Int.min, Int.min..<Int.max,
  ])
  func placesOutsideAreRefused(_ range: Range<Int>) async throws {
    let folder = try TemporaryFolder(with: ["short.mp4": "0123456789"])
    let file = try await DiskFile(folder.place.appending(path: "short.mp4"))
    await #expect(throws: FileError.incomplete) { try await file.bytes(in: range) }
    #expect(try await file.bytes(in: 10..<10).isEmpty)
  }

  /// `shortenedFilesAreReported()` fails if a file that loses its end while it is open stops the
  /// app or gives invented bytes, or if it still counts as complete.
  @Test func shortenedFilesAreReported() async throws {
    let folder = try TemporaryFolder(with: ["short.mp4": "0123456789"])
    let place = folder.place.appending(path: "short.mp4")
    let file = try await DiskFile(place)
    #expect(await file.isComplete())
    let writer = try FileHandle(forWritingTo: place)
    try writer.truncate(atOffset: 9)
    #expect(await !file.isComplete())
    try writer.truncate(atOffset: 5)
    await #expect(throws: FileError.incomplete) { try await file.bytes(in: 0..<10) }
    #expect(try await file.bytes(in: 0..<5) == Array("01234".utf8))
    try writer.truncate(atOffset: 0)
    try writer.close()
    #expect(try await DiskFile(place).isComplete())
  }

  /// `cancelledWorkEnds()` fails if a file is read although nobody wants its content any more.
  @Test func cancelledWorkEnds() async throws {
    let folder = try TemporaryFolder(with: ["short.mp4": "0123456789"])
    let file = try await DiskFile(folder.place.appending(path: "short.mp4"))
    @Sendable func read() async {
      await #expect(throws: FileError.cancelled) { try await file.bytes(in: 0..<10) }
    }
    await withTaskGroup(of: Void.self) { group in
      group.cancelAll()
      group.addTask { await read() }
    }
  }

  /// `unusablePlacesAreExplained()` fails if a wrong place gives the wrong reason, or if a pipe
  /// stops the app while it waits for a writer.
  @Test func unusablePlacesAreExplained() async throws {
    let folder = try TemporaryFolder(with: ["locked.mp4": "", "file.mp4": ""])
    let locked = folder.place.appending(path: "locked.mp4")
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path())
    let pipe = folder.place.appending(path: "pipe.mp4")
    let result = unsafe mkfifo(pipe.path(), 0o600)
    #expect(result == 0)
    let reasons: [(place: URL, reason: FileError)] = [
      (folder.place.appending(path: "missing.mp4"), .missing),
      (folder.place.appending(path: "file.mp4/inside.mp4"), .missing),
      (locked, .forbidden),
      (folder.place, .notAFile),
      (pipe, .notAFile),
    ]
    for (place, reason) in reasons {
      await #expect(throws: reason, "\(place.lastPathComponent)") { try await DiskFile(place) }
    }
  }

  /// `webAddressesAreNotFiles()` fails if an address on the internet opens a file on the Mac that
  /// has the same path.
  @Test func webAddressesAreNotFiles() async throws {
    let address = try #require(URL(string: "https://example.com/etc/hosts"))
    await #expect(throws: FileError.notAFile) { try await DiskFile(address) }
  }

  /// `interfaceStaysFree()` fails if the interface stands still while a disk is slow.
  ///
  /// Other work for the main thread is lined up first. It gets its turn only if opening and reading
  /// leave the main thread.
  @MainActor @Test func interfaceStaysFree() async throws {
    let folder = try TemporaryFolder(with: ["short.mp4": "0123456789"])
    let place = folder.place.appending(path: "short.mp4")
    var turns = 0
    Task { turns += 1 }
    let file = try await DiskFile(place)
    #expect(turns == 1)
    Task { turns += 1 }
    _ = try await file.bytes(in: 0..<10)
    #expect(turns == 2)
  }

  /// `slowDisksDoNotStopOtherWork()` fails if reading uses the few threads that all other work in
  /// the app shares, because one slow memory card could then stop everything.
  ///
  /// The test keeps all of these threads busy, and reads a file from the main thread meanwhile.
  @MainActor @Test func slowDisksDoNotStopOtherWork() async throws {
    let folder = try TemporaryFolder(with: ["short.mp4": "0123456789"])
    let place = folder.place.appending(path: "short.mp4")
    let isRead = DispatchSemaphore(value: 0)
    let threads = ProcessInfo.processInfo.activeProcessorCount
    let (bytes, wereInTime) = try await withThrowingTaskGroup { group in
      for _ in 0..<threads {
        group.addTask { @concurrent in Self.wait(for: isRead) }
      }
      let bytes = try await DiskFile(place).bytes(in: 0..<10)
      for _ in 0..<threads { isRead.signal() }
      var wereInTime: [Bool] = []
      for try await wasInTime in group { wereInTime.append(wasInTime) }
      return (bytes, wereInTime)
    }
    #expect(bytes.count == 10)
    #expect(wereInTime.count == threads && wereInTime.allSatisfy(\.self))
  }

  /// `wait(for:)` keeps a thread busy until a signal comes.
  ///
  /// - Parameter signal: `DispatchSemaphore`. The signal to wait for.
  /// - Returns: `Bool`. `false` if it did not come within two seconds.
  private static func wait(for signal: DispatchSemaphore) -> Bool {
    signal.wait(timeout: .now() + 2) == .success
  }

  /// `disksCanBeEjectedAfterUse()` fails if a file stays open when nothing uses it any more,
  /// because the Mac then refuses to eject the disk.
  @Test func disksCanBeEjectedAfterUse() async throws {
    let folder = try TemporaryFolder(with: ["short.mp4": "0123456789"])
    let place = folder.place.appending(path: "short.mp4")
    let identity = try #require(FilePath(place)).stat().inode
    let isOpen = {
      try FileManager.default.contentsOfDirectory(atPath: "/dev/fd")
        .compactMap { Int32($0).map(FileDescriptor.init(rawValue:)) }
        .contains { (try? $0.stat().inode) == identity }
    }
    let file = try await DiskFile(place)
    #expect(try isOpen())
    _ = consume file
    #expect(try !isOpen())
  }
}
