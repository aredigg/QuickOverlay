// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import System
import Testing

/// `ExplainedErrorTests` guards that the user can understand what went wrong, and what to do.
@Suite struct ExplainedErrorTests {
  /// `faults` holds one error of each kind in this module.
  ///
  /// `[any ExplainedError]`. Without cancelling, which is not a fault.
  static let faults: [any ExplainedError] = [
    FileError.missing, FileError.forbidden, FileError.notAFile, FileError.incomplete,
    FileError.unreadable(.ioError), WebError.offline, WebError.unreachable, WebError.insecure,
    WebError.rejected(status: 404), WebError.failed(.cannotDecodeContentData),
  ]

  /// `messagesAreComplete(_:)` fails if a message lacks a part, or shows how the code names it.
  ///
  /// - Parameter fault: `any ExplainedError`. The error that is shown.
  /// - Throws: An error from the test library if there is no message.
  @Test(arguments: faults)
  func messagesAreComplete(_ fault: any ExplainedError) throws {
    let explanation = try #require(fault.explanation)
    for part in [explanation.problem, explanation.reason, explanation.advice] {
      let text = String(localized: part)
      #expect(text.count > 10 && text.hasSuffix("."), "\(text)")
      #expect(!text.contains("rawValue") && !text.contains("%"), "\(text)")
    }
  }

  /// `everyFaultHasItsOwnMessage()` fails if two faults that need different help look the same.
  @Test func everyFaultHasItsOwnMessage() {
    let problems = Self.faults.compactMap { $0.explanation.map { String(localized: $0.problem) } }
    #expect(Set(problems).count == Self.faults.count)
  }

  /// `alertsShowOurWords()` fails if macOS shows its own general text, such as "The operation
  /// couldn't be completed", instead of the explanation.
  @Test func alertsShowOurWords() {
    let fault: any LocalizedError = FileError.incomplete
    #expect(fault.localizedDescription == "The file is incomplete.")
    #expect(fault.failureReason?.contains("ends too early") == true)
    #expect(fault.recoverySuggestion?.contains("again") == true)
  }

  /// `causesCanBeLookedUp()` fails if a message hides what is needed to find a rare cause, or writes
  /// a code like an ordinary number, such as 1,404.
  @Test func causesCanBeLookedUp() {
    #expect(FileError.unreadable(.ioError).failureReason?.contains("Input/output error") == true)
    #expect(WebError.rejected(status: 1404).failureReason?.contains("1404") == true)
    #expect(WebError.failed(.cannotDecodeContentData).failureReason?.contains("-1016") == true)
  }

  /// `cancellingIsNotAFault()` fails if the user gets a message about something they stopped.
  @Test func cancellingIsNotAFault() {
    #expect(WebError.cancelled.explanation == nil)
  }
}
