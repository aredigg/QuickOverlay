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
        problem: .fileMissingProblem, reason: .fileMissingReason, advice: .fileMissingAdvice)
    case .forbidden:
      ErrorExplanation(
        problem: .fileForbiddenProblem, reason: .fileForbiddenReason, advice: .fileForbiddenAdvice)
    case .notAFile:
      ErrorExplanation(problem: .notAFileProblem, reason: .notAFileReason, advice: .notAFileAdvice)
    case .incomplete:
      ErrorExplanation(
        problem: .fileIncompleteProblem, reason: .fileIncompleteReason,
        advice: .fileIncompleteAdvice)
    case .damaged(let position):
      ErrorExplanation(
        problem: .fileDamagedProblem, reason: .fileDamagedReason(position: String(position)),
        advice: .fileDamagedAdvice)
    case .cancelled:
      nil
    case .unreadable(let code):
      ErrorExplanation(
        problem: .fileUnreadableProblem, reason: .fileUnreadableReason(report: code.description),
        advice: .fileUnreadableAdvice)
    }
  }

  /// `init(_:)` finds the reason behind an error from the Mac.
  ///
  /// - Parameter error: `any Error`. What the Mac reported when a file or a folder was opened or
  ///   read. Foundation wraps the reason in an error of its own.
  init(_ error: any Error) {
    let reason = ((error as NSError).underlyingErrors.first as? POSIXError)?.errorCode
    self =
      switch error as? Errno ?? reason.map({ Errno(rawValue: Int32($0)) }) ?? .ioError {
      case .noSuchFileOrDirectory, .notDirectory: .missing
      case .permissionDenied, .notPermitted: .forbidden
      case let code: .unreadable(code)
      }
  }
}
