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
        problem: "There is no internet connection.",
        reason: "This Mac is not connected to a network, or may not use it now.",
        advice: "Check the connection, and then try again.", bundle: #bundle)
    case .unreachable:
      ErrorExplanation(
        problem: "The server does not respond.",
        reason: "It may be out of order, or the connection may be too slow.",
        advice: "Try again later.", bundle: #bundle)
    case .insecure:
      ErrorExplanation(
        problem: "The connection is not secure.",
        reason: "Others could read or change what is sent, so QuickOverlay did not continue.",
        advice:
          "Use an address that starts with https, and check that the date of this Mac is right.",
        bundle: #bundle)
    case .cancelled:
      nil
    case .rejected(let status):
      ErrorExplanation(
        problem: "The server did not deliver.",
        reason: "It answered with the code \(String(status)).",
        advice: "Check the address, or try again later.", bundle: #bundle)
    case .failed(let code):
      ErrorExplanation(
        problem: "The download failed.",
        reason: "macOS reports the code \(String(code.rawValue)).",
        advice: "Try again later.", bundle: #bundle)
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
