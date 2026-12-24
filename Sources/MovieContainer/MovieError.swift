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
        problem: "The recording is not finished.",
        reason:
          "The index is missing. It tells where the pictures and the data are, and is written last. Another app may still be writing the file, or the camera lost power.",
        advice:
          "Wait until the file is complete, and then open it again. If the camera lost power, put the memory card back in it, and turn it on. Many cameras then repair the recording.",
        bundle: #bundle)
    case .notAMovie:
      ErrorExplanation(
        problem: "This is not an MP4 or MOV file.",
        reason: "The content is something else, whatever the name of the file says.",
        advice: "Choose a video in one of these formats.", bundle: #bundle)
    }
  }
}
