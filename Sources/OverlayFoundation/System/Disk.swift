// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Darwin
public import Foundation
import System

/// `Disk` is anything with files that can be connected, such as a hard disk, a memory card or a
/// network drive.
///
/// ## Purpose
///
/// macOS cannot eject a disk as long as one of its files is open. So the app must know which files
/// are there.
public struct Disk: Hashable, Sendable {
  /// `number` tells the disk from all others.
  ///
  /// `DeviceID`. Only valid as long as the disk is connected. macOS chooses it.
  private let number: DeviceID

  /// `init(_:)` creates the disk with a number.
  ///
  /// - Parameter number: `DeviceID`. As macOS has told it for a file.
  init(_ number: DeviceID) {
    self.number = number
  }

  /// `init(of:)` finds the disk on which something is.
  ///
  /// The result is `nil` if there is nothing at this place. This waits for the disk.
  ///
  /// - Parameter place: `URL`. A file or a folder.
  public init?(of place: URL) {
    guard let details = try? FilePath(place)?.stat() else { return nil }
    self.init(details.deviceID)
  }

  /// `isInUse` tells whether this app has a file open there.
  ///
  /// `Bool`. Also `true` for files that Apple's code has opened for the app.
  public var isInUse: Bool {
    (0..<getdtablesize()).contains { file in
      (try? FileDescriptor(rawValue: file).stat())?.deviceID == number
    }
  }
}
