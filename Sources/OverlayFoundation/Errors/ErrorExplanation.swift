// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `ErrorExplanation` is a message about something that went wrong.
///
/// ## Purpose
///
/// A message helps only if it says what happened, why, and what can be done. All three are needed
/// to create one, so none can be forgotten.
public struct ErrorExplanation: Equatable, Sendable {
  /// `problem` says what happened.
  ///
  /// `LocalizedStringResource`. One short sentence, without names of types or codes.
  public let problem: LocalizedStringResource

  /// `reason` says why it happened.
  ///
  /// `LocalizedStringResource`. Codes are allowed here, because they help to find a rare cause.
  public let reason: LocalizedStringResource

  /// `advice` says what the user can do.
  ///
  /// `LocalizedStringResource`. Something that is likely to help, never only "try again" if there
  /// is more to say.
  public let advice: LocalizedStringResource

  /// `init(problem:reason:advice:)` puts a message together.
  ///
  /// - Parameters:
  ///   - problem: `LocalizedStringResource`. What happened.
  ///   - reason: `LocalizedStringResource`. Why it happened.
  ///   - advice: `LocalizedStringResource`. What the user can do.
  public init(
    problem: LocalizedStringResource, reason: LocalizedStringResource,
    advice: LocalizedStringResource
  ) {
    self.problem = problem
    self.reason = reason
    self.advice = advice
  }
}
