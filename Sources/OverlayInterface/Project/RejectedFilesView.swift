// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import OverlayModel
import SwiftUI

/// `RejectedFilesView` tells which files could not be added, and why.
///
/// ## Purpose
///
/// Many files often have the same fault. The user reads each message only once, with the names of
/// all files below it.
struct RejectedFilesView: View {
  /// `Fault` is one message with its files.
  ///
  /// ## Purpose
  ///
  /// One section of the list.
  private struct Fault {
    /// `explanation` is the message.
    ///
    /// `ErrorExplanation`. The same for all files.
    let explanation: ErrorExplanation

    /// `names` are the names of the files.
    ///
    /// `[String]`. In the order in which they were found.
    var names: [String]
  }

  /// `faults` are all messages.
  ///
  /// `[Fault]`. In the order in which they first appeared.
  private let faults: [Fault]

  /// `count` is how many files there are.
  ///
  /// `Int`. With all messages together.
  private let count: Int

  /// `dismiss` closes the message.
  ///
  /// `DismissAction`. Comes from the sheet that shows this view.
  @Environment(\.dismiss) private var dismiss

  /// `init(_:)` sorts the files by their messages.
  ///
  /// - Parameter files: `[RejectedFile]`. The files that could not be added.
  init(_ files: [RejectedFile]) {
    var faults: [Fault] = []
    for file in files {
      guard let explanation = file.error.explanation else { continue }
      let name = file.place.lastPathComponent
      if let place = faults.firstIndex(where: { $0.explanation == explanation }) {
        faults[place].names.append(name)
      } else {
        faults.append(Fault(explanation: explanation, names: [name]))
      }
    }
    self.faults = faults
    count = files.count
  }

  /// `body` is a list of all messages, and a button to close it.
  ///
  /// `some View`. Shown on top of the window.
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(.itemsNotAdded(count: count))
        .font(.headline)
        .padding(20)
      Divider()
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          ForEach(faults.indices, id: \.self) { section(faults[$0]) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
      }
      Divider()
      Button(.ok) { dismiss() }
        .keyboardShortcut(.defaultAction)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(20)
    }
    .frame(width: 460, height: 360)
  }

  /// `section(_:)` shows one message with its files.
  ///
  /// - Parameter fault: `Fault`. The message.
  /// - Returns: `some View`. What happened, why, and what can be done. The names are below it.
  private func section(_ fault: Fault) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(fault.explanation.problem).font(.body.bold())
      Text(fault.explanation.reason)
      Text(fault.explanation.advice)
      VStack(alignment: .leading, spacing: 4) {
        ForEach(fault.names.indices, id: \.self) { index in
          Label {
            Text(verbatim: fault.names[index])
          } icon: {
            Image(systemName: "doc")
          }
        }
      }
      .foregroundStyle(.secondary)
      .padding(.top, 4)
    }
  }
}
