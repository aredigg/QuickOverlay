// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `ExplainedError` is an error that the user can understand.
///
/// ## Purpose
///
/// Every error in the app follows this protocol, in every module, and `ProjectChecks` demands it.
/// Alerts then never have to show a general text that helps nobody.
public protocol ExplainedError: LocalizedError {
  /// `explanation` is the message for the user.
  ///
  /// `ErrorExplanation?`. `nil` if nothing is wrong, for example because the user cancelled the
  /// work. Then there is no message.
  var explanation: ErrorExplanation? { get }
}

extension ExplainedError {
  /// `errorDescription` says what happened, in the form that Apple's alerts use.
  ///
  /// `String?`. In the language of the app.
  public var errorDescription: String? {
    explanation.map { String(localized: $0.problem) }
  }

  /// `failureReason` says why it happened, in the form that Apple's alerts use.
  ///
  /// `String?`. In the language of the app.
  public var failureReason: String? {
    explanation.map { String(localized: $0.reason) }
  }

  /// `recoverySuggestion` says what can be done, in the form that Apple's alerts use.
  ///
  /// `String?`. In the language of the app.
  public var recoverySuggestion: String? {
    explanation.map { String(localized: $0.advice) }
  }
}
