// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
public import OverlayFoundation

/// `MediaError` tells why a video is not used, although the file itself is fine.
///
/// ## Purpose
///
/// Something must happen when files are dropped on the app, or when a project is opened. If a video
/// does not appear, the app says why.
public enum MediaError: ExplainedError, Equatable {
  /// `noVideos` means that there is no video in a folder.
  case noVideos

  /// `closedFolder` means that the Mac does not let the app look into a folder.
  case closedFolder

  /// `noPictures` means that a file holds only sound or other data.
  case noPictures

  /// `alreadyAdded` means that the project has this video already.
  case alreadyAdded

  /// `otherVideo` means that a file has the name of a video in the project, but is another one.
  case otherVideo

  /// `notOpened` means that the user has cancelled the opening of a video in the project.
  case notOpened

  /// `ejected` means that a video was closed so that its disk can be ejected.
  case ejected

  /// `noMissingVideos` means that a folder has none of the videos that the project misses.
  case noMissingVideos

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
    case .otherVideo:
      ErrorExplanation(
        problem: .otherVideoProblem, reason: .otherVideoReason, advice: .otherVideoAdvice)
    case .notOpened:
      ErrorExplanation(
        problem: .notOpenedProblem, reason: .notOpenedReason, advice: .notOpenedAdvice)
    case .ejected:
      ErrorExplanation(
        problem: .ejectedProblem, reason: .ejectedReason, advice: .ejectedAdvice)
    case .noMissingVideos:
      ErrorExplanation(
        problem: .noMissingVideosProblem, reason: .noMissingVideosReason,
        advice: .noMissingVideosAdvice)
    }
  }
}
