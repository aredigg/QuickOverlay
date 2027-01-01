// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `TestDisk` is a small disk that can really be ejected.
///
/// ## Purpose
///
/// Only macOS can tell whether an app still holds on to a disk. This one is a file that macOS uses
/// like a disk, and the Finder does not show it. Nothing is left of it after the test.
public struct TestDisk: ~Copyable {
  /// `place` is where the files on the disk are.
  ///
  /// `URL`. A folder that only exists as long as the disk is connected.
  public let place: URL

  /// `image` is the file that macOS uses like a disk.
  ///
  /// `URL`. It stays when the disk is ejected.
  private let image: URL

  /// `folder` holds the file.
  ///
  /// `TemporaryFolder`. It is deleted together with this.
  private let folder: TemporaryFolder

  /// `init()` creates an empty disk, and connects it.
  ///
  /// - Throws: `any Error`. If this Mac cannot do that.
  public init() async throws {
    let folder = try TemporaryFolder()
    let place = folder.place.appending(path: "Disk", directoryHint: .isDirectory)
    let image = folder.place.appending(path: "Disk.dmg")
    guard try await Self.run(["image", "create", "blank", "--size", "12m", image.path()]) else {
      throw POSIXError(.EIO)
    }
    try await Self.connect(image, to: place)
    self.folder = folder
    self.place = place
    self.image = image
  }

  /// `deinit` ejects the disk if the test has not done it, even if it is still used.
  deinit {
    guard FileManager.default.fileExists(atPath: place.path()) else { return }
    let process = Self.process(["eject", "force", place.path()])
    try? process.run()
    process.waitUntilExit()
  }

  /// `connect()` connects the disk again after it was ejected.
  ///
  /// - Throws: `any Error`. If this Mac cannot do that.
  public func connect() async throws {
    try await Self.connect(image, to: place)
  }

  /// `connect(_:to:)` lets macOS use a file like a disk.
  ///
  /// - Parameters:
  ///   - image: `URL`. The file.
  ///   - place: `URL`. Where the files on the disk will be.
  /// - Throws: `any Error`. If this Mac cannot do that.
  private static func connect(_ image: URL, to place: URL) async throws {
    let command = ["image", "attach", "--nobrowse", "--mountPoint", place.path(), image.path()]
    guard try await run(command) else { throw POSIXError(.EIO) }
  }

  /// `eject()` asks macOS to eject the disk, as the Finder does it.
  ///
  /// - Returns: `Bool`. `false` if this was not possible, because some app still uses it.
  /// - Throws: `any Error`. If macOS cannot be asked.
  public func eject() async throws -> Bool {
    try await Self.run(["eject", place.path()])
  }

  /// `process(_:)` prepares a command of macOS's tool for disks.
  ///
  /// - Parameter arguments: `[String]`. What it shall do.
  /// - Returns: `Process`. It has not started yet.
  private static func process(_ arguments: [String]) -> Process {
    let process = Process()
    process.executableURL = URL(filePath: "/usr/sbin/diskutil")
    process.arguments = arguments
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    return process
  }

  /// `run(_:)` lets macOS's tool for disks do something, and waits for it.
  ///
  /// - Parameter arguments: `[String]`. What it shall do.
  /// - Returns: `Bool`. `true` if it could.
  /// - Throws: `any Error`. If the tool does not start.
  private static func run(_ arguments: [String]) async throws -> Bool {
    let process = process(arguments)
    return try await withCheckedThrowingContinuation { next in
      process.terminationHandler = { next.resume(returning: $0.terminationStatus == 0) }
      do { try process.run() } catch { next.resume(throwing: error) }
    }
  }
}
