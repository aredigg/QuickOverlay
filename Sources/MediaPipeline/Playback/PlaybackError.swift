// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
public import OverlayFoundation

/// `PlaybackError` tells why a recording cannot be played.
///
/// ## Purpose
///
/// The app can read files that macOS cannot play. The user must learn that the app is not broken,
/// and what helps.
public enum PlaybackError: ExplainedError, Equatable {
  /// `noDecoder` means that this Mac cannot read how the pictures are stored.
  case noDecoder

  /// `refused(code:)` means that macOS does not play the recording for another reason.
  ///
  /// - Parameter code: `Int`. The number of the error from AVFoundation.
  case refused(code: Int)

  /// `init(_:)` translates what macOS reports.
  ///
  /// - Parameter error: `any Error`. The error from AVFoundation, or one of these.
  init(_ error: any Error) {
    self = error as? PlaybackError ?? .refused(code: (error as NSError).code)
  }

  /// `explanation` is the message for the user.
  ///
  /// `ErrorExplanation?`. Never `nil`.
  public var explanation: ErrorExplanation? {
    switch self {
    case .noDecoder:
      ErrorExplanation(
        problem: .noDecoderProblem, reason: .noDecoderReason, advice: .noDecoderAdvice)
    case .refused(let code):
      ErrorExplanation(
        problem: .notPlayedProblem, reason: .notPlayedReason(code: "\(code)"),
        advice: .notPlayedAdvice)
    }
  }
}
