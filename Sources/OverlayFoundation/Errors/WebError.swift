// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `WebError` tells why content did not arrive from the internet.
///
/// ## Purpose
///
/// Keeps apart what the user can do something about, so that a message can say what to do.
public enum WebError: ExplainedError, Equatable {
  /// `offline` means that the Mac has no connection to the internet.
  case offline

  /// `unreachable` means that the server does not answer.
  case unreachable

  /// `insecure` means that others could have read or changed the content on the way.
  case insecure

  /// `cancelled` means that the content is not wanted any more, which is not a fault.
  case cancelled

  /// `rejected(status:)` means that the server answered, but did not deliver.
  ///
  /// - Parameter status: `Int`. The number that the server gave as the reason, for example 404.
  case rejected(status: Int)

  /// `failed(_:)` stands for all other reasons.
  ///
  /// `URLError.Code`. What the Mac reported.
  case failed(URLError.Code)

  /// `explanation` is the message for the user.
  ///
  /// `ErrorExplanation?`. `nil` for `cancelled`.
  public var explanation: ErrorExplanation? {
    switch self {
    case .offline:
      ErrorExplanation(
        problem: .internetOfflineProblem, reason: .internetOfflineReason,
        advice: .internetOfflineAdvice)
    case .unreachable:
      ErrorExplanation(
        problem: .serverUnreachableProblem, reason: .serverUnreachableReason,
        advice: .serverUnreachableAdvice)
    case .insecure:
      ErrorExplanation(
        problem: .connectionInsecureProblem, reason: .connectionInsecureReason,
        advice: .connectionInsecureAdvice)
    case .cancelled:
      nil
    case .rejected(let status):
      ErrorExplanation(
        problem: .serverRejectedProblem, reason: .serverRejectedReason(code: String(status)),
        advice: .serverRejectedAdvice)
    case .failed(let code):
      ErrorExplanation(
        problem: .downloadFailedProblem, reason: .downloadFailedReason(code: String(code.rawValue)),
        advice: .downloadFailedAdvice)
    }
  }

  /// `init(_:)` finds the reason behind an error from the Mac.
  ///
  /// - Parameter error: `any Error`. What the Mac reported when content was fetched.
  init(_ error: any Error) {
    self =
      switch (error as? URLError)?.code ?? .unknown {
      case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
        .offline
      case .timedOut, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
        .networkConnectionLost:
        .unreachable
      case .secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
        .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid,
        .appTransportSecurityRequiresSecureConnection:
        .insecure
      case .cancelled:
        .cancelled
      case let code:
        .failed(code)
      }
  }
}
