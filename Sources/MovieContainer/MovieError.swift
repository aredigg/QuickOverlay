// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
public import OverlayFoundation

/// `MovieError` tells why a video file cannot be opened.
///
/// ## Purpose
///
/// Keeps apart what the user can do something about, so that a message can say what to do.
public enum MovieError: ExplainedError, Equatable {
  /// `unreadable(_:)` means that the file cannot be read, or that it is damaged too much.
  ///
  /// `FileError`. What is wrong with the file.
  case unreadable(FileError)

  /// `unfinished` means that the index is missing, because the file is still being written, or
  /// because the camera lost power.
  case unfinished

  /// `notAMovie` means that the file has another format than MP4 and MOV.
  case notAMovie

  /// `explanation` is the message for the user.
  ///
  /// `ErrorExplanation?`. `nil` if the user has cancelled the reading.
  public var explanation: ErrorExplanation? {
    switch self {
    case .unreadable(let error):
      error.explanation
    case .unfinished:
      ErrorExplanation(
        problem: .recordingUnfinishedProblem, reason: .recordingUnfinishedReason,
        advice: .recordingUnfinishedAdvice)
    case .notAMovie:
      ErrorExplanation(
        problem: .notAMovieProblem, reason: .notAMovieReason, advice: .notAMovieAdvice)
    }
  }
}
