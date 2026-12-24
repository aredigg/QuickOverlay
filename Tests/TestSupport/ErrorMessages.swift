// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
public import OverlayFoundation
public import Testing

/// `ErrorMessages` checks what the user is told about errors.
///
/// ## Purpose
///
/// Every module has its own errors, and all of them must help the user in the same way.
public enum ErrorMessages {
  /// `check(_:sourceLocation:)` fails the test if a message lacks a part, shows how the code names
  /// something, or looks like the message about another error.
  ///
  /// - Parameters:
  ///   - faults: `[any ExplainedError]`. One error of each kind in a module.
  ///   - sourceLocation: `SourceLocation`. Where a fault is shown.
  public static func check(
    _ faults: [any ExplainedError], sourceLocation: SourceLocation = #_sourceLocation
  ) {
    let explanations = faults.compactMap(\.explanation)
    #expect(explanations.count == faults.count, sourceLocation: sourceLocation)
    for explanation in explanations {
      for part in [explanation.problem, explanation.reason, explanation.advice] {
        let text = String(localized: part)
        #expect(text.count > 10 && text.hasSuffix("."), "\(text)", sourceLocation: sourceLocation)
        #expect(!text.contains("rawValue"), "\(text)", sourceLocation: sourceLocation)
        #expect(!text.contains("%"), "\(text)", sourceLocation: sourceLocation)
      }
    }
    let problems = Set(explanations.map { String(localized: $0.problem) })
    #expect(problems.count == faults.count, "\(problems)", sourceLocation: sourceLocation)
  }
}
