// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import System
import TestSupport
import Testing

/// `ExplainedErrorTests` guards that the user can understand what went wrong, and what to do.
@Suite struct ExplainedErrorTests {
  /// `messagesHelp()` fails if a message lacks a part, shows how the code names something, or looks
  /// like the message about a fault that needs different help.
  @Test func messagesHelp() {
    ErrorMessages.check([
      FileError.missing, FileError.forbidden, FileError.notAFile, FileError.incomplete,
      FileError.damaged(position: 0), FileError.unreadable(.ioError), WebError.offline,
      WebError.unreachable, WebError.insecure, WebError.rejected(status: 404),
      WebError.failed(.cannotDecodeContentData),
    ])
  }

  /// `alertsShowOurWords()` fails if macOS shows its own general text, such as "The operation
  /// couldn't be completed", instead of the explanation.
  @Test func alertsShowOurWords() {
    let fault: any LocalizedError = FileError.incomplete
    #expect(fault.localizedDescription == "The file is incomplete.")
    #expect(fault.failureReason?.contains("ends too early") == true)
    #expect(fault.recoverySuggestion?.contains("again") == true)
  }

  /// `causesCanBeLookedUp()` fails if a message hides what is needed to find a rare cause, or
  /// writes a code like an ordinary number, such as 1,404.
  @Test func causesCanBeLookedUp() {
    #expect(FileError.unreadable(.ioError).failureReason?.contains("Input/output error") == true)
    #expect(FileError.damaged(position: 1404).failureReason?.contains("1404") == true)
    #expect(WebError.rejected(status: 1404).failureReason?.contains("1404") == true)
    #expect(WebError.failed(.cannotDecodeContentData).failureReason?.contains("-1016") == true)
  }

  /// `cancellingIsNotAFault()` fails if the user gets a message about something they stopped.
  @Test func cancellingIsNotAFault() {
    #expect(WebError.cancelled.explanation == nil)
    #expect(FileError.cancelled.explanation == nil)
  }
}
