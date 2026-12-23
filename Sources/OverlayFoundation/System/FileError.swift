// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import System

/// `FileError` tells why a file cannot be read.
///
/// ## Purpose
///
/// Keeps apart what the user can do something about, so that a message can say what to do.
public enum FileError: Error, Equatable {
  /// `missing` means that there is no file at this place.
  case missing

  /// `forbidden` means that the Mac does not let the app read the file.
  case forbidden

  /// `notAFile` means that there is something else at this place, for example a folder.
  case notAFile

  /// `incomplete` means that the file ends before the part that was asked for.
  case incomplete

  /// `unreadable(_:)` means that the disk does not deliver, for example because it was pulled out.
  ///
  /// `Errno`. What the Mac reported.
  case unreadable(Errno)

  /// `init(_:)` finds the reason behind an error from the Mac.
  ///
  /// - Parameter error: `any Error`. What the Mac reported when a file was opened or read.
  init(_ error: any Error) {
    self =
      switch error as? Errno ?? .ioError {
      case .noSuchFileOrDirectory, .notDirectory: .missing
      case .permissionDenied, .notPermitted: .forbidden
      case let code: .unreadable(code)
      }
  }
}
