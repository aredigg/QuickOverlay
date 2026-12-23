// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `WorkListRuleTests` guards that the work list tells the truth about the state of the work.
@Suite struct WorkListRuleTests {
  /// `marksInOrderPass(_:)` fails if a correct item is reported.
  ///
  /// - Parameter marks: `String`. The marks in front of an item.
  @Test(arguments: ["☐ ☐ ☐", "☑ ☐ ☐", "☑ ☑ ☐", "☑ ☑ ☑"])
  func marksInOrderPass(_ marks: String) {
    let text = "# Todo\n\n- \(marks) **1.2** Build it.\n- **Video:** later (O11)\n"
    #expect(WorkListRule().lines(in: text, at: "Todo.md").isEmpty)
  }

  /// `marksOutOfOrderAreFound(_:)` fails if an item can be completed before it is tested.
  ///
  /// - Parameter marks: `String`. The marks in front of an item, with the space after them.
  @Test(arguments: ["☐ ☑ ☐ ", "☐ ☐ ☑ ", "☑ ☐ ☑ ", "☐ ☑ ☑ ", "☐ ☐ ", "☑☑☑ ", "x x x ", ""])
  func marksOutOfOrderAreFound(_ marks: String) {
    let text = "# Todo\n\n- \(marks)**1.2** Build it.\n"
    #expect(WorkListRule().lines(in: text, at: "Todo.md") == [3])
  }

  /// `otherFilesAreLeftAlone()` fails if lists in other documents are taken for the work list.
  @Test func otherFilesAreLeftAlone() {
    #expect(WorkListRule().lines(in: "- **1.2** Text", at: "README.md").isEmpty)
  }
}
