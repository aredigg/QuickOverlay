// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import SwiftUI

/// `ExplanationView` shows a problem where the user expects something else.
///
/// ## Purpose
///
/// Says what happened, why, and what can be done. The type parameter `Actions` is the kind of the
/// buttons that help.
struct ExplanationView<Actions: View>: View {
  /// `explanation` is the message.
  ///
  /// `ErrorExplanation?`. `nil` if nothing is wrong.
  private let explanation: ErrorExplanation?

  /// `actions` are the buttons.
  ///
  /// `Actions`. Below the message.
  private let actions: Actions

  /// `init(_:actions:)` creates the view.
  ///
  /// - Parameters:
  ///   - error: `any ExplainedError`. The problem.
  ///   - actions: `() -> Actions`. The buttons that help.
  init(_ error: any ExplainedError, @ViewBuilder actions: () -> Actions) {
    explanation = error.explanation
    self.actions = actions()
  }

  /// `body` is the message in the middle of a black area.
  ///
  /// `some View`. Fills the space it is given, and covers what is behind it.
  var body: some View {
    if let explanation {
      ContentUnavailableView {
        Label {
          Text(explanation.problem)
        } icon: {
          Image(systemName: "exclamationmark.triangle")
        }
      } description: {
        Text(explanation.reason)
        Text(explanation.advice)
      } actions: {
        actions
      }
      .background(.black, ignoresSafeAreaEdges: [])
    }
  }
}
