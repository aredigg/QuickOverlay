// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
public import OverlayFoundation

/// `ProjectFileError` tells why a project cannot be opened or saved.
///
/// ## Purpose
///
/// Whether the app is too old or the file is damaged makes a great difference to the user, because
/// only one of them can be solved with an update.
public enum ProjectFileError: ExplainedError, Equatable {
  /// `newer` means that a later version of the app has saved the project.
  case newer

  /// `damaged` means that something is missing, or that it is no project at all.
  case damaged

  /// `unsavable` means that the project contains a value that cannot be written.
  case unsavable

  /// `explanation` is the message for the user.
  ///
  /// `ErrorExplanation?`. Never `nil`.
  public var explanation: ErrorExplanation? {
    switch self {
    case .newer:
      ErrorExplanation(
        problem: .newerProjectProblem, reason: .newerProjectReason, advice: .newerProjectAdvice)
    case .damaged:
      ErrorExplanation(
        problem: .damagedProjectProblem, reason: .damagedProjectReason,
        advice: .damagedProjectAdvice)
    case .unsavable:
      ErrorExplanation(
        problem: .unsavableProjectProblem, reason: .unsavableProjectReason,
        advice: .unsavableProjectAdvice)
    }
  }
}
