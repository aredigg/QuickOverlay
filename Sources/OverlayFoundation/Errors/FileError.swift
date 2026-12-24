// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
public import System

/// `FileError` tells why a file cannot be read.
///
/// ## Purpose
///
/// Keeps apart what the user can do something about, so that a message can say what to do.
public enum FileError: ExplainedError, Equatable {
  /// `missing` means that there is no file at this place.
  case missing

  /// `forbidden` means that the Mac does not let the app read the file.
  case forbidden

  /// `notAFile` means that there is something else at this place, for example a folder.
  case notAFile

  /// `incomplete` means that the file ends before the part that was asked for.
  case incomplete

  /// `damaged(position:)` means that the content does not fit together, whatever its format is.
  ///
  /// - Parameter position: `Int`. The byte where this was found, counted from the start of the
  ///   file.
  case damaged(position: Int)

  /// `cancelled` means that the content is not wanted any more, which is not a fault.
  case cancelled

  /// `unreadable(_:)` means that the disk does not deliver, for example because it was pulled out.
  ///
  /// `Errno`. What the Mac reported.
  case unreadable(Errno)

  /// `explanation` is the message for the user.
  ///
  /// `ErrorExplanation?`. `nil` for `cancelled`.
  public var explanation: ErrorExplanation? {
    switch self {
    case .missing:
      ErrorExplanation(
        problem: "The file was not found.",
        reason: "It was moved or deleted, or its disk is not connected.",
        advice: "Connect the disk, or choose the file again.", bundle: #bundle)
    case .forbidden:
      ErrorExplanation(
        problem: "The file cannot be opened.",
        reason: "This Mac does not allow QuickOverlay to read it.",
        advice:
          "Choose the file again. If that does not help, change its permissions in the Finder.",
        bundle: #bundle)
    case .notAFile:
      ErrorExplanation(
        problem: "This is not a file.",
        reason:
          "It is a folder, an internet address or something else that has no content to read.",
        advice: "Choose a video or a data file.", bundle: #bundle)
    case .incomplete:
      ErrorExplanation(
        problem: "The file is incomplete.",
        reason: "It ends too early. Copying may have stopped, or the camera may have lost power.",
        advice: "Copy the file from the camera or the memory card again.", bundle: #bundle)
    case .damaged(let position):
      ErrorExplanation(
        problem: "The file is damaged.",
        reason: "The content at byte \(String(position)) does not fit with the rest.",
        advice:
          "Copy or download the file again. If that does not help, the original is damaged too.",
        bundle: #bundle)
    case .cancelled:
      nil
    case .unreadable(let code):
      ErrorExplanation(
        problem: "The file cannot be read.",
        reason: "The disk does not respond. macOS reports: \(code.description).",
        advice: "Check that the disk is connected, and then try again.", bundle: #bundle)
    }
  }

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
