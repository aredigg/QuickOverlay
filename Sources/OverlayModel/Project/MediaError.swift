// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
public import OverlayFoundation

/// `MediaError` tells why something that the user has chosen does not become a part of the project,
/// although the file itself is fine.
///
/// ## Purpose
///
/// Something must happen when files are dropped on the app. If it cannot use them, it says why.
public enum MediaError: ExplainedError, Equatable {
  /// `noVideos` means that there is no video in a folder.
  case noVideos

  /// `closedFolder` means that the Mac does not let the app look into a folder.
  case closedFolder

  /// `noPictures` means that a file holds only sound or other data.
  case noPictures

  /// `alreadyAdded` means that the project has this video already.
  case alreadyAdded

  /// `explanation` is the message for the user.
  ///
  /// `ErrorExplanation?`. Never `nil`.
  public var explanation: ErrorExplanation? {
    switch self {
    case .noVideos:
      ErrorExplanation(
        problem: .noVideosProblem, reason: .noVideosReason, advice: .noVideosAdvice)
    case .closedFolder:
      ErrorExplanation(
        problem: .closedFolderProblem, reason: .closedFolderReason, advice: .closedFolderAdvice)
    case .noPictures:
      ErrorExplanation(
        problem: .noPicturesProblem, reason: .noPicturesReason, advice: .noPicturesAdvice)
    case .alreadyAdded:
      ErrorExplanation(
        problem: .alreadyAddedProblem, reason: .alreadyAddedReason, advice: .alreadyAddedAdvice)
    }
  }
}
